create table public.bug_report_resolution_deliveries (
 report_id uuid primary key references public.bug_reports(id) on delete cascade,
 sent_at timestamptz not null default now(),
 conversation_id uuid not null,
 sent_by uuid not null
);
alter table public.bug_report_resolution_deliveries enable row level security;
revoke all on public.bug_report_resolution_deliveries from public, anon, authenticated;
grant select,insert on public.bug_report_resolution_deliveries to service_role;

create function public.control_center_bug_resolution_message_v1(p_report_id uuid, p_actor_id uuid, p_body text default null)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
 r public.bug_reports%rowtype;
 delivery public.bug_report_resolution_deliveries%rowtype;
 conversation uuid;
 eligible boolean;
begin
 select * into r from public.bug_reports where id=p_report_id for update;
 if not found then raise exception 'Bug report not found.'; end if;
 select * into delivery from public.bug_report_resolution_deliveries where report_id=r.id;
 eligible := r.user_id is not null and exists(select 1 from public.profiles where id=r.user_id);
 if p_body is not null and delivery.sent_at is null then
   if r.status <> 'resolved' then raise exception 'Save the report as Resolved before sending a message.'; end if;
   if not eligible then raise exception 'No linked inbox account is available for this report.'; end if;
   if p_actor_id is null or not exists(select 1 from public.app_admins where user_id=p_actor_id and is_active) then
     raise exception 'An active source administrator is required.';
   end if;
   if length(btrim(p_body)) not between 1 and 4000 then raise exception 'Message must contain 1–4000 characters.'; end if;
   conversation := public.inbox_send_admin_message_to_user(r.user_id,'Bug report resolved: ' || left(r.page_label,150),btrim(p_body));
   insert into public.bug_report_resolution_deliveries(report_id,conversation_id,sent_by) values(r.id,conversation,p_actor_id) returning * into delivery;
 end if;
 return jsonb_build_object('eligible',eligible,'status',r.status,'sent_at',delivery.sent_at);
end;
$$;
revoke all on function public.control_center_bug_resolution_message_v1(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.control_center_bug_resolution_message_v1(uuid,uuid,text) to service_role;
