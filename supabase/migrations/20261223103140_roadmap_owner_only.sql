-- Production has an owner-specific predicate provisioned privately.
-- Fresh environments deny management until an owner is provisioned privately.
alter policy roadmap_admin_read on public.ppm_roadmap_tasks using (false);
alter policy roadmap_admin_insert on public.ppm_roadmap_tasks with check (false);
alter policy roadmap_admin_update on public.ppm_roadmap_tasks using (false) with check (false);
alter policy roadmap_admin_delete on public.ppm_roadmap_tasks using (false);
alter policy roadmap_private_admin on public.ppm_roadmap_private using (false) with check (false);
