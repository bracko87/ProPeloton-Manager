-- Run only against an isolated database after installing all forum candidates.
begin;
do $test$
begin
 if (select count(*) from public.ppm_forum_categories) <> 8 then raise exception 'Expected eight categories'; end if;
 if has_table_privilege('anon','public.ppm_forum_threads','SELECT') then raise exception 'Anonymous read grant'; end if;
 if has_table_privilege('authenticated','public.ppm_forum_threads','INSERT') then raise exception 'Direct write grant'; end if;
 if has_function_privilege('anon','public.ppm_forum_write_v1(text,uuid,text,text,text,uuid)','EXECUTE') then raise exception 'Anonymous RPC grant'; end if;
 if not exists(select 1 from storage.buckets where id='ppm-forum-images' and not public and file_size_limit=1048576) then raise exception 'Attachment bucket configuration'; end if;
end $test$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}',true);
do $test$
begin
 if exists(select 1 from public.ppm_forum_categories) then raise exception 'Guest can read categories'; end if;
 if public.ppm_forum_is_admin_v1() then raise exception 'Guest admin'; end if;
 if exists(select 1 from public.ppm_forum_category_stats_v1()) then raise exception 'Guest statistics leak'; end if;
end $test$;
rollback;
