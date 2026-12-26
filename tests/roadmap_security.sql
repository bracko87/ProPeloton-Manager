-- Run only against the isolated roadmap test database as postgres.
begin;
insert into auth.users(id,email) values
('11111111-1111-4111-8111-111111111111','roadmap-admin@example.invalid'),
('22222222-2222-4222-8222-222222222222','roadmap-player@example.invalid');
insert into public.app_admins(user_id,email,is_active) values
('11111111-1111-4111-8111-111111111111','roadmap-admin@example.invalid',true);
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$ begin
 if not public.is_app_admin_v1() then raise exception 'Admin not recognized'; end if;
 insert into public.ppm_roadmap_tasks(id,title,published) values
 ('33333333-3333-4333-8333-333333333333','Test public',true),
 ('44444444-4444-4444-8444-444444444444','Test private',false);
 insert into public.ppm_roadmap_private(task_id,internal_notes) values ('33333333-3333-4333-8333-333333333333','Secret');
 update public.ppm_roadmap_tasks set stage='testing' where id='33333333-3333-4333-8333-333333333333';
 if not found then raise exception 'Admin update failed'; end if;
 if (select count(*) from public.ppm_roadmap_tasks where id in ('33333333-3333-4333-8333-333333333333','44444444-4444-4444-8444-444444444444')) <> 2 then raise exception 'Admin read failed'; end if;
 raise notice 'PASS: administrator create, read, move and private notes';
end $$;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
do $$ begin
 if public.is_app_admin_v1() then raise exception 'Player incorrectly recognized as admin'; end if;
 if (select count(*) from public.ppm_roadmap_tasks where id in ('33333333-3333-4333-8333-333333333333','44444444-4444-4444-8444-444444444444')) <> 1 then raise exception 'Player visibility failed'; end if;
 if exists(select 1 from public.ppm_roadmap_private where task_id='33333333-3333-4333-8333-333333333333') then raise exception 'Private notes leaked'; end if;
 update public.ppm_roadmap_tasks set title='Unauthorized' where id='33333333-3333-4333-8333-333333333333';
 if found then raise exception 'Unauthorized update'; end if;
 delete from public.ppm_roadmap_tasks where id='33333333-3333-4333-8333-333333333333';
 if found then raise exception 'Unauthorized delete'; end if;
 begin
 insert into public.ppm_roadmap_tasks(title) values ('Unauthorized');
 raise exception 'Unauthorized insert';
 exception when insufficient_privilege then null;
 end;
 raise notice 'PASS: player read-only access and private data isolation';
end $$;
reset role;
set local role anon;
select set_config('request.jwt.claim.sub','',true);
do $$ begin
 if (select count(*) from public.ppm_roadmap_tasks where id in ('33333333-3333-4333-8333-333333333333','44444444-4444-4444-8444-444444444444')) <> 1 then raise exception 'Visitor visibility failed'; end if;
 begin
 perform 1 from public.ppm_roadmap_private;
 raise exception 'Visitor private access';
 exception when insufficient_privilege then null;
 end;
 raise notice 'PASS: visitor public-only access';
end $$;
rollback;
select 'ROADMAP SECURITY TEST PASSED' as result;
