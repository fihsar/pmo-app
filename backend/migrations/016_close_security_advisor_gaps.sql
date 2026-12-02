-- Migration 016: Close the gaps the Supabase security advisor reports (checked 2 Dec 2026).
--
-- 1. batch_metadata had no RLS, so anyone with the anon key could read, change
--    or delete the "latest batch" numbers the dashboards depend on.
-- 2. Five SECURITY DEFINER functions were executable by anon (through PUBLIC),
--    so dashboard, sales and prospect totals could be read without logging in.
-- 3. profiles had extra policies (not in this repo) with USING/CHECK true, and
--    profiles_update let a user edit their own row. Together they let any
--    signed-in account give itself the Superadmin role.
-- 4. Three functions had no fixed search_path.
--
-- Nothing in the frontend calls these functions without a session, and every
-- profiles write in the app goes through the service-role client
-- (app/api/user-management), so the app should keep working as before.
-- Run as one transaction.

BEGIN;

-- ── 1. batch_metadata ────────────────────────────────────────────────────────
-- Writes come only from update_latest_batch_trigger. Make that trigger run as
-- the table owner so client roles need no write access at all.
ALTER FUNCTION public.update_latest_batch_trigger() SECURITY DEFINER;
ALTER FUNCTION public.update_latest_batch_trigger() SET search_path = public;
REVOKE EXECUTE ON FUNCTION public.update_latest_batch_trigger() FROM PUBLIC, anon, authenticated;

ALTER TABLE public.batch_metadata ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.batch_metadata FROM anon;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON public.batch_metadata FROM authenticated;
GRANT SELECT ON public.batch_metadata TO authenticated;

DROP POLICY IF EXISTS "batch_metadata_select" ON public.batch_metadata;
CREATE POLICY "batch_metadata_select"
  ON public.batch_metadata FOR SELECT TO authenticated
  USING (true);

-- ── 2. Functions callable without login ──────────────────────────────────────
-- Default privileges give EXECUTE to PUBLIC, so revoking from anon alone
-- (as 015 did) is not enough: revoke from PUBLIC too, then grant back to
-- the roles that really call each function.

-- Trigger function: fired by the trigger, never called over the API.
-- Firing a trigger does not check EXECUTE, so nobody needs it.
REVOKE EXECUTE ON FUNCTION public.enforce_project_targets_column_scope() FROM PUBLIC, anon, authenticated;

-- Used inside RLS policies for signed-in users, so authenticated keeps it.
-- Stays SECURITY DEFINER: it reads profiles, whose policies call it.
REVOKE EXECUTE ON FUNCTION public.get_my_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_role() TO authenticated;

-- Dashboard reads. Every table they read already has a SELECT policy of
-- USING (true) for authenticated, so running them as the caller returns the
-- same numbers, and RLS now applies to them like to everything else.
ALTER FUNCTION public.get_dashboard_summary() SECURITY INVOKER;
REVOKE EXECUTE ON FUNCTION public.get_dashboard_summary() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_dashboard_summary() TO authenticated;

ALTER FUNCTION public.get_sales_performance_summary(text, text) SECURITY INVOKER;
REVOKE EXECUTE ON FUNCTION public.get_sales_performance_summary(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_sales_performance_summary(text, text) TO authenticated;

ALTER FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) SECURITY INVOKER;
REVOKE EXECUTE ON FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) TO authenticated;

ALTER FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) SECURITY INVOKER;
REVOKE EXECUTE ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) TO authenticated;

-- Called by signed-in pages and by the server with the service role.
ALTER FUNCTION public.get_latest_batch(text) SET search_path = public;
REVOKE EXECUTE ON FUNCTION public.get_latest_batch(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_latest_batch(text) TO authenticated, service_role;

-- ── 3. profiles: stop self-promotion to Superadmin ───────────────────────────
-- These four policies are not in any migration here and allow everything to
-- any signed-in user. Permissive policies are OR-ed, so they cancel out the
-- role checks from migration 005.
DROP POLICY IF EXISTS "profiles_select_authenticated" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_authenticated" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_authenticated" ON public.profiles;
DROP POLICY IF EXISTS "profiles_delete_authenticated" ON public.profiles;

-- profiles_update let a user update their own row, including the role column.
-- The app never updates profiles from the browser, so limit it to Superadmin.
DROP POLICY IF EXISTS "profiles_update" ON public.profiles;
CREATE POLICY "profiles_update"
  ON public.profiles FOR UPDATE TO authenticated
  USING (public.get_my_role() = 'Superadmin')
  WITH CHECK (public.get_my_role() = 'Superadmin');

-- anon has no policy on profiles, but should not hold table rights either.
REVOKE ALL ON public.profiles FROM anon;

-- ── 4. Fixed search_path ─────────────────────────────────────────────────────
ALTER FUNCTION public.set_updated_at() SET search_path = public;

COMMIT;

-- ── Rollback (only if something breaks) ──────────────────────────────────────
-- ALTER TABLE public.batch_metadata DISABLE ROW LEVEL SECURITY;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON public.batch_metadata TO anon, authenticated;
-- ALTER FUNCTION public.update_latest_batch_trigger() SECURITY INVOKER;
-- ALTER FUNCTION public.get_dashboard_summary() SECURITY DEFINER;
-- ALTER FUNCTION public.get_sales_performance_summary(text, text) SECURITY DEFINER;
-- ALTER FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) SECURITY DEFINER;
-- ALTER FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) SECURITY DEFINER;
-- (The profiles policies dropped above should not be restored.)
