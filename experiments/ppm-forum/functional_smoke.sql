begin;
insert into auth.users(id,email,is_anonymous) values ('00000000-0000-4000-8000-000000000011','member@example.test',false),('00000000-0000-4000-8000-000000000012','admin@example.test',false);
insert into public.profiles(id,username) values ('00000000-0000-4000-8000-000000000011','Member'),('00000000-0000-4000-8000-000000000012','Admin');
insert into public.ppm_forum_admins values ('00000000-0000-4000-8000-000000000012');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000011","role":"authenticated","is_anonymous":false}',true);
do $test$
declare tid uuid;
begin
 if public.ppm_forum_is_admin_v1() then raise exception 'Member admin'; end if;
 if (select count(*) from public.ppm_forum_categories)<>8 then raise exception 'Member read failed'; end if;
 begin
 perform public.ppm_forum_write_v1('create',null,'announcements','Forbidden','Body');
 raise exception 'Unexpected success';
 exception when others then if sqlerrm<>'Category unavailable' then raise; end if; end;
 tid:=public.ppm_forum_write_v1('create',null,'general','Test topic','Test body');
 perform public.ppm_forum_write_v1('edit',tid,null,null,'Edited body');
 if not exists(select 1 from public.ppm_forum_threads where id=tid and body='Edited body') then raise exception 'Edit failed'; end if;
 perform set_config('ppm.test_thread',tid::text,true);
end $test$;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000012","role":"authenticated","is_anonymous":false}',true);
do $test$
declare tid uuid:=current_setting('ppm.test_thread')::uuid; rid uuid;
begin
 if not public.ppm_forum_is_admin_v1() then raise exception 'Admin missing'; end if;
 rid:=public.ppm_forum_write_v1('reply',tid,null,null,'Admin reply');
 perform public.ppm_forum_like_set_v1(tid,false,true);
 if not exists(select 1 from public.ppm_forum_likes_v1(tid) where post_id=tid and likes=1 and liked) then raise exception 'Like failed'; end if;
 perform public.ppm_forum_write_v1('pin',tid);
 perform public.ppm_forum_write_v1('lock',tid);
 if not exists(select 1 from public.ppm_forum_threads where id=tid and pinned and locked) then raise exception 'Moderation failed'; end if;
 perform public.ppm_forum_write_v1('delete',tid,null,null,null,rid);
 if exists(select 1 from public.ppm_forum_replies where id=rid) then raise exception 'Reply removal failed'; end if;
end $test$;
rollback;
