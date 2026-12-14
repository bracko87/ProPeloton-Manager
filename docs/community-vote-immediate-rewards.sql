-- Immediate challenge rewards. Run as one database migration before releasing the updated UI.
-- Preserve existing provider configuration, eligibility, event deduplication and Premium behavior.
set local lock_timeout = '5s';
lock table public.community_vote_balances in share row exclusive mode;
CREATE OR REPLACE FUNCTION public.apply_verified_community_vote_v1(p_provider text, p_event_id text, p_token uuid, p_claim_user uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 cfg public.community_vote_providers%rowtype;
 intent public.community_vote_intents%rowtype;
 bal public.community_vote_balances%rowtype;
 prev public.community_vote_events%rowtype;
 t timestamptz := clock_timestamp();
 today date;
 cycle integer; streak_n integer; held integer; monthly integer; milestone integer;
 last_vote timestamptz;
 paid integer := 0;
begin
 if current_user <> 'service_role' then raise exception 'service role required'; end if;
 if p_event_id is null or length(p_event_id) not between 1 and 128 or p_token is null then raise exception 'invalid event'; end if;
 select * into cfg from public.community_vote_providers where provider=p_provider for share;
 if not found or not cfg.enabled then return jsonb_build_object('status','disabled'); end if;
 select * into intent from public.community_vote_intents where token=p_token and provider=p_provider for update;
 if not found then return jsonb_build_object('status','unknown_token'); end if;
 if p_claim_user is not null and (not cfg.self_claim_allowed or intent.user_id<>p_claim_user) then return jsonb_build_object('status','not_allowed'); end if;
 -- Global per-account serialization also covers concurrent callbacks from different providers.
 select * into bal from public.community_vote_balances where user_id=intent.user_id for update;
 if not found or bal.suspended then return jsonb_build_object('status','not_enrolled_or_suspended'); end if;
 select * into prev from public.community_vote_events where (provider=p_provider and event_id=p_event_id) or token=p_token limit 1;
 if found then
   if prev.user_id<>intent.user_id or prev.token<>p_token then raise exception 'event ownership mismatch'; end if;
   return jsonb_build_object('status','duplicate','coin_delta',0);
 end if;
 t:=clock_timestamp(); today:=(t at time zone 'UTC')::date;
 if (intent.created_at at time zone 'UTC')::date<>today then return jsonb_build_object('status','expired'); end if;
 if p_claim_user is not null and t<intent.created_at+interval '30 seconds' then return jsonb_build_object('status','too_early'); end if;
 if intent.expires_at<t then return jsonb_build_object('status','expired'); end if;
 -- The service adapter must also verify permanent account eligibility when issuing the token.
 select max(received_at) into last_vote from public.community_vote_events where user_id=intent.user_id and provider=p_provider;
 -- Independent global reward rule: one rewarded vote per provider/account/UTC calendar day.
 if last_vote is not null and (last_vote at time zone 'UTC')::date >= (t at time zone 'UTC')::date then
   return jsonb_build_object('status','daily_limit','coin_delta',0,'next_daily_reset',((t at time zone 'UTC')::date+1)::timestamp at time zone 'UTC');
 end if;
 if last_vote is not null and (
   (cfg.cooldown_seconds is not null and t<last_vote+make_interval(secs=>cfg.cooldown_seconds)) or
   (cfg.utc_period_hours is not null and floor(extract(epoch from t)/(cfg.utc_period_hours*3600))=floor(extract(epoch from last_vote)/(cfg.utc_period_hours*3600)))
 ) then return jsonb_build_object('status','cooldown','coin_delta',0); end if;
 -- Require the full configured daily set. Disabled sites never count.
 -- Activation must be reviewed separately; all providers are disabled by default.
 insert into public.community_vote_events(provider,event_id,token,user_id,received_at,confirmation_method)
 values(p_provider,p_event_id,p_token,intent.user_id,t,case when p_claim_user is null then 'verified' else 'self_confirmed' end);
 if bal.last_completed<today-1 then
   bal.cycle_day:=0; bal.streak:=0; bal.pending_coins:=0; bal.monthly_paid:=0; bal.last_completed:=null;
   update public.community_vote_balances set cycle_day=0,streak=0,pending_coins=0,monthly_paid=0,last_completed=null where user_id=intent.user_id;
 end if;
 if bal.last_completed is distinct from today and (select count(*) from public.community_vote_providers where enabled and provider in ('vote4us','webgamejp','browsergamestop','browsermmorpg','arena_top100','browsergameradar'))=6 and not exists(
   select 1 from public.community_vote_providers p where p.enabled and not exists(
     select 1 from public.community_vote_events e where e.provider=p.provider and e.user_id=intent.user_id and (e.received_at at time zone 'UTC')::date=today
   )
 ) then
   cycle:=bal.cycle_day+1; streak_n:=bal.streak+1; monthly:=bal.monthly_paid;
   milestone:=case when streak_n=30 then 30 when cycle in (2,4,7) then cycle else 0 end;
   held:=0;
   paid:=case when cycle in (2,4) then 3 when cycle=7 then 4 else 0 end;
   if cycle=7 then cycle:=0; end if;
   if streak_n=30 then
     paid:=45-monthly; held:=0; cycle:=0; streak_n:=0;
     insert into public.community_vote_premium_entitlements(user_id,completed_day) values(intent.user_id,today);
     monthly:=0;
   else monthly:=monthly+paid; end if;
   if paid>0 then
     perform public.apply_coin_delta(intent.user_id,paid,'community_vote_reward',
       jsonb_build_object('system_key','community_challenge_'||today::text,'category','community_vote','completed_day',today,'milestone',milestone));
   end if;
   update public.community_vote_events set credited_coins=paid where token=p_token;
   update public.community_vote_balances set last_completed=today,cycle_day=cycle,streak=streak_n,pending_coins=held,monthly_paid=monthly where user_id=intent.user_id;
 end if;
 return jsonb_build_object('status',case when p_claim_user is null then 'verified' else 'self_confirmed' end,'coin_delta',paid);
end $function$;
CREATE OR REPLACE FUNCTION public.flush_community_vote_notifications_v1(p_user uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare item record; msg text; notice_title text; lang text; messages jsonb := $translations${"en":{"title":"Voting Challenge","activated":"Your Voting Challenge is active.","day2":"You earned 3 pending Coins.","day4":"You earned 3 more pending Coins.","day7":"Seven days completed. 10 Coins have been secured.","day30":"Thirty days completed. You earned 45 Coins in total and a 10-day limited Premium voucher.","reset":"A daily challenge was missed. Pending Coins were cancelled; secured rewards remain.","reminder":"Complete your remaining daily votes before midnight UTC."},"de":{"title":"Abstimmungs-Challenge","activated":"Deine Abstimmungs-Challenge ist aktiv.","day2":"Du hast 3 vorgemerkte Coins verdient.","day4":"Du hast 3 weitere vorgemerkte Coins verdient.","day7":"Sieben Tage abgeschlossen. 10 Coins sind gesichert.","day30":"30 Tage abgeschlossen. Du hast insgesamt 45 Coins und einen Gutschein für 10 Tage eingeschränktes Premium verdient.","reset":"Ein Tag wurde verpasst. Vorgemerkte Coins wurden gelöscht; gesicherte Belohnungen bleiben.","reminder":"Schließe deine verbleibenden täglichen Stimmen vor Mitternacht UTC ab."},"sr":{"title":"Izazov glasanja","activated":"Tvoj izazov glasanja je aktivan.","day2":"Osvojio si 3 Coins na čekanju.","day4":"Osvojio si još 3 Coins na čekanju.","day7":"Sedam dana završeno. Osigurano je 10 Coins.","day30":"Trideset dana završeno. Osvojio si ukupno 45 Coins i vaučer za 10 dana ograničenog Premiuma.","reset":"Propušten je dan. Coins na čekanju su poništeni; osigurane nagrade ostaju.","reminder":"Završi preostala dnevna glasanja pre ponoći UTC."},"hr":{"title":"Izazov glasanja","activated":"Tvoj izazov glasanja je aktivan.","day2":"Osvojio si 3 Coins na čekanju.","day4":"Osvojio si još 3 Coins na čekanju.","day7":"Sedam dana završeno. Osigurano je 10 Coins.","day30":"Trideset dana završeno. Osvojio si ukupno 45 Coins i vaučer za 10 dana ograničenog Premiuma.","reset":"Propušten je dan. Coins na čekanju su poništeni; osigurane nagrade ostaju.","reminder":"Završi preostala dnevna glasanja prije ponoći UTC."},"es":{"title":"Desafío de votación","activated":"Tu desafío de votación está activo.","day2":"Has ganado 3 Coins pendientes.","day4":"Has ganado 3 Coins pendientes más.","day7":"Siete días completados. Has asegurado 10 Coins.","day30":"Treinta días completados. Has ganado 45 Coins en total y un vale de 10 días de Premium limitado.","reset":"Has omitido un día. Se cancelaron las Coins pendientes; conservas las recompensas aseguradas.","reminder":"Completa tus votos diarios restantes antes de medianoche UTC."},"it":{"title":"Sfida di voto","activated":"La tua sfida di voto è attiva.","day2":"Hai guadagnato 3 Coins in sospeso.","day4":"Hai guadagnato altri 3 Coins in sospeso.","day7":"Sette giorni completati. Hai acquisito 10 Coins.","day30":"Trenta giorni completati. Hai guadagnato 45 Coins totali e un buono per 10 giorni di Premium limitato.","reset":"Hai saltato un giorno. I Coins in sospeso sono annullati; i premi acquisiti restano.","reminder":"Completa i voti giornalieri rimanenti entro mezzanotte UTC."},"fr":{"title":"Défi de vote","activated":"Ton défi de vote est actif.","day2":"Tu as gagné 3 Coins en attente.","day4":"Tu as gagné 3 Coins en attente supplémentaires.","day7":"Sept jours terminés. Tu as acquis 10 Coins.","day30":"Trente jours terminés. Tu as gagné 45 Coins au total et un bon de 10 jours de Premium limité.","reset":"Un jour a été manqué. Les Coins en attente ont été annulés ; les récompenses acquises sont conservées.","reminder":"Termine tes votes quotidiens restants avant minuit UTC."},"ru":{"title":"Испытание голосования","activated":"Ваше испытание голосования активно.","day2":"Вы получили 3 ожидающих Coins.","day4":"Вы получили ещё 3 ожидающих Coins.","day7":"Семь дней завершены. Начислено 10 Coins.","day30":"Тридцать дней завершены. Вы получили всего 45 Coins и ваучер на 10 дней ограниченного Premium.","reset":"День пропущен. Ожидающие Coins отменены; полученные награды сохраняются.","reminder":"Завершите оставшиеся ежедневные голосования до полуночи UTC."}}$translations$::jsonb; delivered integer:=0; result text; today date:=(now() at time zone 'UTC')::date;
begin
 if current_user<>'service_role' then raise exception 'service role required'; end if;
 select split_part(lower(coalesce(preferred_language,'en')),'-',1) into lang from public.profiles where id=p_user;
 if lang is null or not (messages ? lang) then lang:='en'; end if;
 notice_title:=messages->lang->>'title';
 -- Reset stale progress even if the player merely opens the challenge.
 update public.community_vote_balances set last_completed=null,cycle_day=0,streak=0,pending_coins=0,monthly_paid=0 where user_id=p_user and last_completed<today-1 and not suspended;
 -- Show a reminder on return visits in the last six hours of an incomplete challenge day.
 insert into public.community_vote_notification_outbox(user_id,event_key,kind)
 select user_id,'reminder:'||today::text,'reminder' from public.community_vote_balances where user_id=p_user and not suspended and streak>0 and last_completed<today and extract(hour from now() at time zone 'UTC')>=18
 on conflict do nothing;
 for item in select * from public.community_vote_notification_outbox where user_id=p_user and delivered_at is null order by created_at,event_key limit 20 for update skip locked loop
  -- Milestone confirmation is rendered from the committed wallet ledger, not the inbox.
  if item.kind in ('day2','day4','day7','day30','reset') then
   update public.community_vote_notification_outbox set delivered_at=now() where user_id=item.user_id and event_key=item.event_key;
   continue;
  end if;
  msg:=messages->lang->>item.kind;
  begin
   result:=public.create_user_game_notification_v1(item.user_id,'WELCOME_MESSAGE',notice_title,msg,'/dashboard/overview',jsonb_build_object('category','community_vote','kind',item.kind),'community_vote:'||item.event_key,null);
   if result is not null then update public.community_vote_notification_outbox set delivered_at=now() where user_id=item.user_id and event_key=item.event_key; delivered:=delivered+1; end if;
  exception when others then
   -- Keep undelivered entries for retry; no financial operation depends on notification delivery.
   continue;
  end;
 end loop;
 return delivered;
end $function$;
-- Reconcile only still-eligible legacy pending rewards; use the same per-user/date
-- wallet idempotency key as normal settlement. Abort if any invariant differs.
do $reconcile$
declare b record; m integer; earned_day date; actual integer; expected integer;
begin
 for b in select * from public.community_vote_balances where pending_coins>0 for update loop
  if b.suspended or b.last_completed is null or b.last_completed < (now() at time zone 'UTC')::date-1 then
   raise exception 'Unexpected suspended or expired legacy pending reward; review before migration';
  end if;
  expected:=case when b.cycle_day in (2,3) then 3 when b.cycle_day in (4,5,6) then 6 else 0 end;
  if expected<>b.pending_coins then raise exception 'Legacy pending reward invariant failed'; end if;
  foreach m in array array[2,4] loop
   if b.cycle_day<m then continue; end if;
   earned_day:=b.last_completed-(b.cycle_day-m);
   if (select count(distinct provider) from public.community_vote_events where user_id=b.user_id and (received_at at time zone 'UTC')::date=earned_day and provider in ('vote4us','webgamejp','browsergamestop','browsermmorpg','arena_top100','browsergameradar'))<>6 then
    raise exception 'Legacy reward lacks six recorded completions';
   end if;
   if exists(select 1 from public.user_coin_ledger where user_id=b.user_id and payload_json->>'system_key'='community_challenge_'||earned_day::text) then
    raise exception 'Legacy pending reward already has a wallet transaction; review before migration';
   end if;
   perform public.apply_coin_delta(b.user_id,3,'community_vote_reward',jsonb_build_object('system_key','community_challenge_'||earned_day::text,'category','community_vote','completed_day',earned_day,'milestone',m,'reconciled',true));
   select coalesce(sum(delta),0) into actual from public.user_coin_ledger where user_id=b.user_id and reason='community_vote_reward' and payload_json->>'system_key'='community_challenge_'||earned_day::text;
   if actual<>3 then raise exception 'Wallet ledger verification failed'; end if;
   update public.community_vote_events set credited_coins=3 where token=(select token from public.community_vote_events where user_id=b.user_id and (received_at at time zone 'UTC')::date=earned_day order by received_at desc,token desc limit 1);
  end loop;
  update public.community_vote_balances set pending_coins=0,monthly_paid=monthly_paid+b.pending_coins where user_id=b.user_id;
 end loop;
end $reconcile$;
