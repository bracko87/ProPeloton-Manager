-- Roadmap V1: public-safe content and separately protected source records.
create table public.ppm_roadmap_tasks (
 id uuid primary key default gen_random_uuid(),
 title text not null check (length(trim(title)) between 1 and 300),
 description text not null default '',
 stage text not null default 'ideas' check (stage in ('ideas','planned','development','testing','ready','deployment','completed','archived')),
 position numeric not null default 0,
 priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
 labels text[] not null default '{}',
 due_at timestamptz,
 published boolean not null default false,
 created_at timestamptz not null default now()
);
create index ppm_roadmap_tasks_order_idx on public.ppm_roadmap_tasks(stage,position,id);
create table public.ppm_roadmap_private (
 task_id uuid primary key references public.ppm_roadmap_tasks(id) on delete cascade,
 internal_notes text not null default '',
 trello_card_id text unique,
 source_payload jsonb not null default '{}'::jsonb
);
alter table public.ppm_roadmap_tasks enable row level security;
alter table public.ppm_roadmap_private enable row level security;
revoke all on public.ppm_roadmap_tasks, public.ppm_roadmap_private from public, anon, authenticated;
grant select on public.ppm_roadmap_tasks to anon, authenticated;
grant insert, update, delete on public.ppm_roadmap_tasks to authenticated;
grant select, insert, update, delete on public.ppm_roadmap_private to authenticated;
grant all on public.ppm_roadmap_tasks, public.ppm_roadmap_private to service_role;
create policy roadmap_published_read on public.ppm_roadmap_tasks for select to anon, authenticated using (published);
create policy roadmap_admin_read on public.ppm_roadmap_tasks for select to authenticated using ((select public.is_app_admin_v1()));
create policy roadmap_admin_insert on public.ppm_roadmap_tasks for insert to authenticated with check ((select public.is_app_admin_v1()));
create policy roadmap_admin_update on public.ppm_roadmap_tasks for update to authenticated using ((select public.is_app_admin_v1())) with check ((select public.is_app_admin_v1()));
create policy roadmap_admin_delete on public.ppm_roadmap_tasks for delete to authenticated using ((select public.is_app_admin_v1()));
create policy roadmap_private_admin on public.ppm_roadmap_private for all to authenticated using ((select public.is_app_admin_v1())) with check ((select public.is_app_admin_v1()));
