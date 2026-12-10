CREATE OR REPLACE FUNCTION public.control_center_bug_resolution_message_v1(p_report_id uuid, p_actor_id uuid, p_body text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
   update public.inbox_conversation_participants set archived_at=null where conversation_id=conversation and user_id=r.user_id;
   insert into public.bug_report_resolution_deliveries(report_id,conversation_id,sent_by) values(r.id,conversation,p_actor_id) returning * into delivery;
 end if;
 return jsonb_build_object('eligible',eligible,'status',r.status,'sent_at',delivery.sent_at);
end;
$function$;
