-- Prevent the only administrator from deleting their own account.
-- The preflight RPC lets both account-deletion screens stop before removing media;
-- the guard inside delete_my_account remains authoritative against races or bypasses.

CREATE OR REPLACE FUNCTION public.can_delete_my_account()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT
    (SELECT auth.uid()) IS NOT NULL
    AND (
      NOT EXISTS (
        SELECT 1
        FROM public.admin_users
        WHERE user_id = (SELECT auth.uid())
      )
      OR (
        SELECT count(*)
        FROM public.admin_users
      ) > 1
    );
$function$;

REVOKE ALL ON FUNCTION public.can_delete_my_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_delete_my_account() TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'You must be signed in to delete your account.';
  END IF;

  -- Serialize account deletions so two administrators cannot both pass
  -- the last-admin count check concurrently.
  PERFORM pg_advisory_xact_lock(hashtext('scrap_market_uae_last_admin_delete'));

  IF EXISTS (
    SELECT 1
    FROM public.admin_users
    WHERE user_id = v_user
  ) AND (
    SELECT count(*)
    FROM public.admin_users
  ) <= 1 THEN
    RAISE EXCEPTION 'The only Admin account cannot be deleted. Add another Admin first.';
  END IF;

  DELETE FROM public.messages
   WHERE sender_id = v_user
      OR receiver_id = v_user
      OR ad_id IN (SELECT id FROM public.ads WHERE user_id = v_user);

  DELETE FROM public.ad_reports
   WHERE reporter_id = v_user
      OR target_user_id = v_user
      OR ad_id IN (SELECT id FROM public.ads WHERE user_id = v_user);

  DELETE FROM public.user_blocks
   WHERE blocker_id = v_user OR blocked_id = v_user;

  DELETE FROM public.ads WHERE user_id = v_user;

  DELETE FROM public.admin_users WHERE user_id = v_user;

  DELETE FROM auth.users WHERE id = v_user;
END;
$function$;
