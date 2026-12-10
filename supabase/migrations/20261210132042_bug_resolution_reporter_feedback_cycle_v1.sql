alter table public.bug_report_resolution_deliveries add column delivery_id uuid not null default gen_random_uuid(), add column message_id uuid, add column response text check(response in ('fixed','persists')), add column response_body text, add column responded_at timestamptz;
alter table public.bug_report_resolution_deliveries drop constraint bug_report_resolution_deliveries_pkey, add primary key(delivery_id), add unique(message_id);
create index bug_report_resolution_deliveries_report_idx on public.bug_report_resolution_deliveries(report_id,sent_at desc);
create unique index bug_report_resolution_one_pending_idx on public.bug_report_resolution_deliveries(report_id) where response is null;
alter table public.bug_reports add column resolution_feedback_revision integer not null default 0;
create or replace function public.control_center_bug_resolution_message_v1(p_report_id uuid,p_actor_id uuid,p_body text default null)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare r public.bug_reports%rowtype; d public.bug_report_resolution_deliveries%rowtype; conv uuid; msg uuid; eligible boolean; history jsonb;
begin
 select * into r from public.bug_reports where id=p_report_id for update;
 if not found then raise exception 'Bug report not found.'; end if;
 select * into d from public.bug_report_resolution_deliveries where report_id=r.id order by sent_at desc,delivery_id desc limit 1;
 eligible := r.user_id is not null and exists(select 1 from public.profiles where id=r.user_id);
 if p_body is not null and (d.delivery_id is null or d.response is not null) then
  if r.status <> 'resolved' then raise exception 'Save the report as Resolved before sending a message.'; end if;
  if not eligible then raise exception 'No linked inbox account is available for this report.'; end if;
  if p_actor_id is null or not exists(select 1 from public.app_admins where user_id=p_actor_id and is_active) then raise exception 'An active source administrator is required.'; end if;
  if length(btrim(p_body)) not between 1 and 4000 then raise exception 'Message must contain 1–4000 characters.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(r.user_id::text,0));
  conv := public.inbox_get_or_create_admin_conversation(r.user_id);
  update public.inbox_conversations set subject='Bug report resolved: '||left(r.page_label,150) where id=conv;
  insert into public.inbox_messages(conversation_id,sender_user_id,sender_kind,sender_label,body) values(conv,null,'admin','Admin',btrim(p_body)) returning id into msg;
  update public.inbox_conversation_participants set archived_at=null where conversation_id=conv and user_id=r.user_id;
  insert into public.bug_report_resolution_deliveries(report_id,conversation_id,sent_by,message_id,sent_at) values(r.id,conv,p_actor_id,msg,clock_timestamp()) returning * into d;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('delivery_id',x.delivery_id,'sent_at',x.sent_at,'response',x.response,'response_body',x.response_body,'responded_at',x.responded_at,'message',m.body) order by x.sent_at desc),'[]'::jsonb) into history from public.bug_report_resolution_deliveries x left join public.inbox_messages m on m.id=x.message_id where x.report_id=r.id;
 return jsonb_build_object('eligible',eligible,'status',r.status,'sent_at',case when d.response is null then d.sent_at else null end,'history',history);
end; $$;
revoke all on function public.control_center_bug_resolution_message_v1(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.control_center_bug_resolution_message_v1(uuid,uuid,text) to service_role;
create function public.inbox_bug_resolution_feedback_v1(p_conversation_id uuid)
returns table(delivery_id uuid,message_id uuid,page_label text,response text,response_body text,responded_at timestamptz,can_respond boolean) language sql security definer set search_path='' as $$
 select d.delivery_id,d.message_id,b.page_label,d.response,d.response_body,d.responded_at,(d.response is null and b.status='resolved') from public.bug_report_resolution_deliveries d join public.bug_reports b on b.id=d.report_id where (select auth.uid()) is not null and b.user_id=(select auth.uid()) and d.conversation_id=p_conversation_id and exists(select 1 from public.inbox_conversation_participants cp where cp.conversation_id=d.conversation_id and cp.user_id=(select auth.uid()))
$$;
revoke all on function public.inbox_bug_resolution_feedback_v1(uuid) from public,anon,authenticated;
grant execute on function public.inbox_bug_resolution_feedback_v1(uuid) to authenticated;
create function public.inbox_respond_bug_resolution_v1(p_delivery_id uuid,p_response text,p_body text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); rid uuid; r public.bug_reports%rowtype; d public.bug_report_resolution_deliveries%rowtype; body text:=nullif(btrim(p_body),'');
begin
 if uid is null then raise exception 'Authentication required.'; end if;
 if p_response is null or p_response not in ('fixed','persists') then raise exception 'Invalid response.'; end if;
 if p_response='persists' and (body is null or length(body)>4000) then raise exception 'Describe the remaining issue (1–4000 characters).'; end if;
 if p_response='fixed' then body:=null; end if;
 select x.report_id into rid from public.bug_report_resolution_deliveries x join public.bug_reports b on b.id=x.report_id where x.delivery_id=p_delivery_id and b.user_id=uid and exists(select 1 from public.inbox_conversation_participants cp where cp.conversation_id=x.conversation_id and cp.user_id=uid);
 if not found then raise exception 'Resolution not found.'; end if;
 select * into r from public.bug_reports where id=rid and user_id=uid for update;
 if not found then raise exception 'Resolution not found.'; end if;
 select * into d from public.bug_report_resolution_deliveries where delivery_id=p_delivery_id;
 if d.response is not null then
  if d.response=p_response and d.response_body is not distinct from body then return jsonb_build_object('ok',true,'response',d.response); end if;
  raise exception 'A response has already been submitted.';
 end if;
 if r.status<>'resolved' then raise exception 'This resolution is no longer awaiting feedback.'; end if;
 update public.bug_report_resolution_deliveries set response=p_response,response_body=body,responded_at=clock_timestamp() where delivery_id=d.delivery_id;
 update public.bug_reports set status=case when p_response='fixed' then 'closed' else 'open' end, resolved_at=case when p_response='fixed' then resolved_at else null end,updated_at=clock_timestamp(),resolution_feedback_revision=resolution_feedback_revision+case when p_response='persists' then 1 else 0 end where id=rid;
 if p_response='persists' then delete from public.bug_report_admin_reads where bug_report_id=rid; end if;
 return jsonb_build_object('ok',true,'response',p_response);
end; $$;
revoke all on function public.inbox_respond_bug_resolution_v1(uuid,text,text) from public,anon,authenticated;
grant execute on function public.inbox_respond_bug_resolution_v1(uuid,text,text) to authenticated;
