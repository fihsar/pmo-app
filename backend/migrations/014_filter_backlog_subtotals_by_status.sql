-- Include the selected Backlog status in the subtotal RPC.
-- The old six-argument function must be removed to avoid ambiguous RPC calls
-- when optional arguments are omitted.
DROP FUNCTION IF EXISTS public.get_backlog_subtotals(integer, text, text, text, boolean, text);

CREATE FUNCTION public.get_backlog_subtotals(
  p_batch_number        integer,
  p_search_query        text    DEFAULT '',
  p_start_date          text    DEFAULT NULL,
  p_end_date            text    DEFAULT NULL,
  p_invoice_date_empty  boolean DEFAULT false,
  p_category_filter     text    DEFAULT 'all',
  p_status_filter       text    DEFAULT 'all'
)
RETURNS TABLE (sum_total numeric, sum_gp_acc numeric)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    COALESCE(SUM(total), 0)::numeric AS sum_total,
    COALESCE(SUM(gp_acc), 0)::numeric AS sum_gp_acc
  FROM public.project_targets
  WHERE batch_number = p_batch_number
    AND (invoice_date IS NULL OR invoice_date < '2025-01-01' OR invoice_date >= '2026-01-01')
    AND (
      p_search_query = '' OR
      project_id ILIKE '%' || p_search_query || '%' OR
      customer ILIKE '%' || p_search_query || '%' OR
      project_name ILIKE '%' || p_search_query || '%' OR
      project_manager ILIKE '%' || p_search_query || '%' OR
      account_manager ILIKE '%' || p_search_query || '%' OR
      term_of_payment_sales ILIKE '%' || p_search_query || '%' OR
      category ILIKE '%' || p_search_query || '%' OR
      status ILIKE '%' || p_search_query || '%'
    )
    AND (p_start_date IS NULL OR p_start_date = '' OR target_date >= (p_start_date::timestamptz AT TIME ZONE 'Asia/Jakarta')::date)
    AND (p_end_date IS NULL OR p_end_date = '' OR target_date <= (p_end_date::timestamptz AT TIME ZONE 'Asia/Jakarta')::date)
    AND (NOT p_invoice_date_empty OR invoice_date IS NULL)
    AND (
      p_category_filter = 'all' OR
      (p_category_filter = 'CSS' AND category = 'CSS') OR
      (p_category_filter = 'FCC' AND category = 'FCC') OR
      (p_category_filter = 'UNCLASSIFIED' AND (category = 'UNCLASSIFIED' OR category IS NULL OR category = '')) OR
      category = p_category_filter
    )
    AND (
      p_status_filter = 'all' OR
      (p_status_filter = 'ON TRACK' AND (status IS NULL OR status = '' OR status ILIKE 'ON TRACK')) OR
      status ILIKE p_status_filter
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) TO authenticated;
