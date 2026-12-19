import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://scrap-market-uae.github.io",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authHeader = req.headers.get("Authorization") || "";
  const token = authHeader.replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "Authentication required" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const vapidPublic = Deno.env.get("VAPID_PUBLIC_KEY");
  const vapidPrivate = Deno.env.get("VAPID_PRIVATE_KEY");
  const vapidSubject = Deno.env.get("VAPID_SUBJECT") || "mailto:support@scrap-market-uae.github.io";
  if (!supabaseUrl || !serviceKey || !vapidPublic || !vapidPrivate) {
    return json({ error: "Push service is not configured yet." }, 503);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  if (authError || !authData.user) return json({ error: "Invalid session" }, 401);

  let input: { message_id?: string };
  try {
    input = await req.json();
  } catch {
    return json({ error: "Invalid JSON" }, 400);
  }
  if (!input.message_id || !/^[0-9a-f-]{36}$/i.test(input.message_id)) {
    return json({ error: "A valid message_id is required" }, 400);
  }

  const { data: message, error: messageError } = await admin
    .from("messages")
    .select("id,sender_id,receiver_id,sender_name,body,ad_id")
    .eq("id", input.message_id)
    .maybeSingle();

  if (messageError || !message) return json({ error: "Message not found" }, 404);
  if (message.sender_id !== authData.user.id) return json({ error: "Not allowed" }, 403);

  const { data: ad } = await admin
    .from("ads")
    .select("title,category")
    .eq("id", message.ad_id)
    .maybeSingle();

  const { data: subscriptions, error: subscriptionError } = await admin
    .from("push_subscriptions")
    .select("id,endpoint,p256dh,auth")
    .eq("user_id", message.receiver_id);

  if (subscriptionError) return json({ error: "Could not load push subscriptions" }, 500);
  if (!subscriptions?.length) return json({ sent: 0, reason: "No subscribed devices" });

  webpush.setVapidDetails(vapidSubject, vapidPublic, vapidPrivate);
  const title = (message.sender_name || "New marketplace message").slice(0, 80);
  const itemLabel = ad?.title || ad?.category || "your advertisement";
  const payload = JSON.stringify({
    title,
    body: `New message about ${itemLabel}: ${String(message.body || "").slice(0, 110)}`,
    url: "https://scrap-market-uae.github.io/Scrap-Market-UAE/#page-messages",
    tag: `scrap-message-${message.id}`,
  });

  let sent = 0;
  let failed = 0;
  for (const row of subscriptions) {
    try {
      await webpush.sendNotification(
        { endpoint: row.endpoint, keys: { p256dh: row.p256dh, auth: row.auth } },
        payload,
        { TTL: 60 * 60 * 24 },
      );
      sent++;
    } catch (error) {
      failed++;
      const statusCode = (error as { statusCode?: number })?.statusCode;
      if (statusCode === 404 || statusCode === 410) {
        await admin.from("push_subscriptions").delete().eq("id", row.id);
      } else {
        console.error("Push delivery failed", statusCode || "unknown");
      }
    }
  }

  return json({ sent, failed });
});
