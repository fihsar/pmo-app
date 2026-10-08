-- This project grants EXECUTE to anon through default function privileges.
-- Backlog totals are only used by signed-in dashboard users.
REVOKE EXECUTE ON FUNCTION public.get_backlog_subtotals(integer, text, text, text, boolean, text, text) FROM anon;
