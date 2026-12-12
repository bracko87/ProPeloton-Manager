-- Apply after the challenge and Premium schema. Notification failures never reverse earned rewards.
begin;
create table public.community_vote_notification_outbox (
 user_id uuid not null references auth.users(id) on delete cascade,
 event_key text not null, kind text not null check(kind in ('activated','day2','day4','day7','day30','reset','reminder')),
 created_at timestamptz not null default now(), delivered_at timestamptz,
 primary key(user_id,event_key)
);
alter table public.community_vote_notification_outbox enable row level security;
revoke all on public.community_vote_notification_outbox from public,anon,authenticated;
grant select,insert,update on public.community_vote_notification_outbox to service_role;
create function public.community_vote_enqueue_notification_v1() returns trigger
language plpgsql security invoker set search_path='' as $body$
declare kind text; key text; day text;
begin
 day:=coalesce(new.last_completed,(now() at time zone 'UTC')::date)::text;
 if tg_op='INSERT' then kind:='activated';key:='activated';
 elsif old.last_completed is not null and new.last_completed is null then kind:='reset';key:='reset:'||old.last_completed::text;
 elsif new.last_completed is distinct from old.last_completed and new.last_completed is not null then
  kind:=case when old.streak=29 and new.streak=0 then 'day30' when old.cycle_day=6 and new.cycle_day=0 then 'day7' when new.cycle_day=2 then 'day2' when new.cycle_day=4 then 'day4' end;
  key:=kind||':'||day;
 end if;
 if kind is not null then insert into public.community_vote_notification_outbox(user_id,event_key,kind) values(new.user_id,key,kind) on conflict do nothing; end if;
 return new;
end $body$;
revoke all on function public.community_vote_enqueue_notification_v1() from public,anon,authenticated;
grant execute on function public.community_vote_enqueue_notification_v1() to service_role;
create trigger community_vote_notify after insert or update on public.community_vote_balances for each row execute function public.community_vote_enqueue_notification_v1();
create function public.flush_community_vote_notifications_v1(p_user uuid) returns integer
language plpgsql security invoker set search_path='' as $body$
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
end $body$;
revoke all on function public.flush_community_vote_notifications_v1(uuid) from public,anon,authenticated;
grant execute on function public.flush_community_vote_notifications_v1(uuid) to service_role;
commit;
