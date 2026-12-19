-- Secure Admin-only count of all registered Supabase Auth users.
-- User profile fields are stored in each user's own auth metadata.
CREATE OR REPLACE FUNCTION public.admin_registered_user_count()
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Admin access required.';
  END IF;

  RETURN (SELECT count(*)::bigint FROM auth.users);
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_registered_user_count() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_registered_user_count() FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_registered_user_count() TO authenticated;
