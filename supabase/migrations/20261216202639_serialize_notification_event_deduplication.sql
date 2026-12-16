CREATE OR REPLACE FUNCTION public.create_user_game_notification_v1(p_user_id uuid, p_type_code text, p_title text, p_message text, p_action_url text DEFAULT NULL::text, p_payload_json jsonb DEFAULT '{}'::jsonb, p_event_key text DEFAULT NULL::text, p_expires_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_source_code text;
  v_code text;
  v_type_id public.notification_types.id%type;
  v_notification_id public.notifications.id%type;
  v_existing_notification_id public.notifications.id%type;
  v_payload jsonb;
begin
  v_source_code := upper(btrim(coalesce(p_type_code,'')));
  v_code := public.notification_canonical_type_code_v2(p_type_code);
  if v_code is null then return null; end if;

  select nt.id into v_type_id
  from public.notification_types nt
  where nt.code=v_code and nt.is_active=true
  limit 1;

  if v_type_id is null then
    raise exception 'Notification type not found or inactive: %',v_code;
  end if;

  v_payload := coalesce(p_payload_json,'{}'::jsonb)
    || jsonb_build_object(
      'event_key',p_event_key,
      'type_code',v_code,
      'source_type_code',v_source_code
    );

  if nullif(btrim(p_event_key),'') is not null then
    perform pg_advisory_xact_lock(hashtextextended(p_user_id::text || ':' || p_event_key, 0));
    select n.id into v_existing_notification_id
    from public.notifications n
    join public.user_notifications un on un.notification_id=n.id
    where un.user_id=p_user_id
      and n.payload_json->>'event_key'=p_event_key
      and un.deleted_at is null
    limit 1;

    if v_existing_notification_id is not null then
      return v_existing_notification_id::text;
    end if;
  end if;

  if v_code='FINANCE_CLUB_LIQUIDATED'
     and nullif(v_payload->>'club_id','') is not null then
    select n.id into v_existing_notification_id
    from public.notifications n
    join public.user_notifications un on un.notification_id=n.id
    join public.notification_types nt on nt.id=n.type_id
    where un.user_id=p_user_id
      and un.deleted_at is null
      and nt.code='FINANCE_CLUB_LIQUIDATED'
      and n.payload_json->>'club_id'=v_payload->>'club_id'
    order by n.id desc
    limit 1;

    if v_existing_notification_id is not null then
      return v_existing_notification_id::text;
    end if;
  end if;

  insert into public.notifications(
    type_id,title,message,source,created_by_user_id,action_url,payload_json,expires_at,created_at
  )
  values(
    v_type_id,p_title,p_message,'game',null,p_action_url,v_payload,p_expires_at,now()
  )
  returning id into v_notification_id;

  insert into public.user_notifications(
    user_id,notification_id,status,read_at,deleted_at,created_at
  )
  values(
    p_user_id,v_notification_id,'unread',null,null,now()
  );

  return v_notification_id::text;
end;
$function$;

CREATE OR REPLACE FUNCTION public.upsert_user_daily_game_notification_v1(p_user_id uuid, p_type_code text, p_title text, p_message text, p_action_url text, p_payload_json jsonb, p_event_key text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_type_id bigint;
  v_id bigint;
  v_payload jsonb;
  v_message text;
  v_changed boolean:=false;
begin
  if nullif(btrim(p_event_key),'') is null then
    raise exception 'Daily notification event key is required';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text || ':' || p_event_key, 0));
  select id into v_type_id from public.notification_types
  where code=p_type_code and is_active=true limit 1;
  if v_type_id is null then raise exception 'Notification type not found or inactive: %',p_type_code; end if;

  v_payload:=coalesce(p_payload_json,'{}'::jsonb)||jsonb_build_object('event_key',p_event_key,'type_code',p_type_code);
  v_message:=public.notification_daily_summary_message_v1(p_type_code,v_payload,p_message);

  select n.id into v_id
  from public.notifications n
  join public.user_notifications un on un.notification_id=n.id
  where un.user_id=p_user_id and un.deleted_at is null and n.payload_json->>'event_key'=p_event_key
  order by n.id desc limit 1;

  if v_id is null then
    insert into public.notifications(type_id,title,message,source,action_url,payload_json,created_at)
    values(v_type_id,p_title,v_message,'game',p_action_url,v_payload,now()) returning id into v_id;
    insert into public.user_notifications(user_id,notification_id,status,created_at)
    values(p_user_id,v_id,'unread',now());
  else
    select (n.type_id is distinct from v_type_id or n.title is distinct from p_title or n.message is distinct from v_message
      or n.action_url is distinct from p_action_url or n.payload_json is distinct from v_payload)
    into v_changed from public.notifications n where n.id=v_id;
    if v_changed then
      update public.notifications set type_id=v_type_id,title=p_title,message=v_message,action_url=p_action_url,payload_json=v_payload
      where id=v_id;
      if p_type_code <> 'RACE_APPLICATION_DAILY_UPDATE' then
        update public.user_notifications set status='unread',read_at=null
        where user_id=p_user_id and notification_id=v_id and deleted_at is null;
      end if;
    end if;
  end if;
  return v_id;
end;
$function$;
