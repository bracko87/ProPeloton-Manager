\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email) values ('10000000-0000-4000-8000-000000000001','blog-test-a@example.invalid'),('10000000-0000-4000-8000-000000000002','blog-test-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $$ begin
 if public.ppm_blog_unread_count_v1() <> 13 then raise exception 'Initial unread count incorrect'; end if;
 if has_function_privilege(current_user,'public.ppm_blog_publish_release_v1(integer,text,text)','EXECUTE') then raise exception 'Player can publish'; end if;
end $$;
select public.ppm_blog_mark_read_v1(array[0,63]);
select public.ppm_blog_mark_read_v1(array[0,63]);
do $$ begin
 if public.ppm_blog_unread_count_v1() <> 11 then raise exception 'Read count or idempotency failed'; end if;
end $$;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
do $$ begin
 if public.ppm_blog_unread_count_v1() <> 13 then raise exception 'User isolation failed'; end if;
 if exists(select 1 from public.ppm_blog_reads) then raise exception 'Other user reads exposed'; end if;
end $$;
reset role;
do $$ begin
 if has_function_privilege('anon','public.ppm_blog_unread_count_v1()','EXECUTE') then raise exception 'Anonymous RPC access'; end if;
 if public.ppm_blog_publish_release_v1(63,'Test release','Local regression test') <> 64 then raise exception 'Release increment failed'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $$ begin
 if public.ppm_blog_unread_count_v1() <> 12 then raise exception 'New release unread count failed'; end if;
end $$;
reset role;
rollback;
select 'PASS: unread counts, duplicate reads, user isolation, RPC permissions and release increment; all test data rolled back' as result;
