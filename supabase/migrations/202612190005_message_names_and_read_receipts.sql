-- Add sender display names and durable unread/read state for private conversations.
ALTER TABLE public.messages
  ADD COLUMN IF NOT EXISTS sender_name text,
  ADD COLUMN IF NOT EXISTS read_at timestamptz;

UPDATE public.messages AS m
SET sender_name = COALESCE(
  NULLIF(BTRIM(u.raw_user_meta_data ->> 'full_name'), ''),
  NULLIF(BTRIM(u.raw_user_meta_data ->> 'name'), ''),
  'Marketplace user'
)
FROM auth.users AS u
WHERE u.id = m.sender_id
  AND (m.sender_name IS NULL OR BTRIM(m.sender_name) = '');

UPDATE public.messages
SET sender_name = 'Marketplace user'
WHERE sender_name IS NULL OR BTRIM(sender_name) = '';

-- Treat pre-existing messages as already read; only new incoming messages start unread.
UPDATE public.messages SET read_at = created_at WHERE read_at IS NULL;

CREATE OR REPLACE FUNCTION private.set_message_sender_name()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR auth.uid() <> NEW.sender_id THEN
    RAISE EXCEPTION 'Message sender must match the signed-in user.';
  END IF;

  SELECT COALESCE(
    NULLIF(BTRIM(u.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(BTRIM(u.raw_user_meta_data ->> 'name'), ''),
    'Marketplace user'
  )
  INTO NEW.sender_name
  FROM auth.users AS u
  WHERE u.id = NEW.sender_id;

  NEW.read_at := NULL;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.set_message_sender_name() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS set_message_sender_name_before_insert ON public.messages;
CREATE TRIGGER set_message_sender_name_before_insert
BEFORE INSERT ON public.messages
FOR EACH ROW EXECUTE FUNCTION private.set_message_sender_name();

CREATE OR REPLACE FUNCTION private.protect_message_read_receipt()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.ad_id IS DISTINCT FROM OLD.ad_id
     OR NEW.sender_id IS DISTINCT FROM OLD.sender_id
     OR NEW.receiver_id IS DISTINCT FROM OLD.receiver_id
     OR NEW.body IS DISTINCT FROM OLD.body
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.sender_name IS DISTINCT FROM OLD.sender_name THEN
    RAISE EXCEPTION 'Message content and participants cannot be edited.';
  END IF;

  IF NEW.read_at IS DISTINCT FROM OLD.read_at
     AND auth.uid() IS DISTINCT FROM OLD.receiver_id THEN
    RAISE EXCEPTION 'Only the message recipient can mark it as read.';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.protect_message_read_receipt() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS protect_message_read_receipt_before_update ON public.messages;
CREATE TRIGGER protect_message_read_receipt_before_update
BEFORE UPDATE ON public.messages
FOR EACH ROW EXECUTE FUNCTION private.protect_message_read_receipt();

DROP POLICY IF EXISTS "Recipients can mark messages as read" ON public.messages;
CREATE POLICY "Recipients can mark messages as read"
ON public.messages
FOR UPDATE
TO authenticated
USING (receiver_id = (SELECT auth.uid()))
WITH CHECK (receiver_id = (SELECT auth.uid()));

REVOKE UPDATE ON public.messages FROM anon, authenticated;
GRANT UPDATE (read_at) ON public.messages TO authenticated;
