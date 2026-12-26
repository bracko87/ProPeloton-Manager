-- Production owner authorization is provisioned privately.
-- Fresh environments fail closed until the matching owner policies and RPC are configured.
create function public.can_manage_ppm_roadmap_v1() returns boolean language sql stable security invoker set search_path = '' as $$ select false $$;
revoke all on function public.can_manage_ppm_roadmap_v1() from public, anon;
grant execute on function public.can_manage_ppm_roadmap_v1() to authenticated;
