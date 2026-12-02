-- Rollback for migration 016. Run only if the app breaks after 016.
-- Puts batch_metadata and the functions back the way they were before 016.
-- It deliberately does NOT bring back the four open profiles policies or the
-- self-edit profiles_update policy: the app never used them (all profile
-- writes go through the service-role API), and they let any signed-in
-- account make itself Superadmin.

BEGIN;

-- batch_metadata
DROP POLICY IF EXISTS "batch_metadata_select" ON public.batch_metadata;
ALTER TABLE public.batch_metadata DISABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.batch_metadata TO anon, authenticated;

ALTER FUNCTION public.update_latest_batch_trigger() SECURITY INVOKER;
GRANT EXECUTE ON FUNCTION public.update_latest_batch_trigger() TO PUBLIC, anon, authenticated;

-- functions
ALTER FUNCTION public.get_dashboard_summary() SECURITY DEFINER;
ALTER FUNCTION public.get_sales_performance_summary(text, text) SECURITY DEFINER;
ALTER FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) SECURITY DEFINER;
ALTER FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION public.get_dashboard_summary() TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_sales_performance_summary(text, text) TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_prospects_subtotals(integer, text, text, text, text) TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_role() TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_latest_batch(text) TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_project_targets_column_scope() TO PUBLIC, anon, authenticated;
-- get_backlog_subtotals: before 016 only authenticated and service_role had it.
GRANT EXECUTE ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) TO authenticated;

-- The search_path settings from 016 are harmless and stay.

COMMIT;
