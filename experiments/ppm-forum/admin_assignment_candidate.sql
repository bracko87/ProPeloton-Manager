-- Run after core, extensions and batch statistics candidates.
-- Supply the verified administrator UUID as a bound parameter in the deployment session.
begin;
do $$
begin
 if (select count(*) from public.ppm_forum_admins) <> 0 then
   raise exception 'Initial administrator registry must be empty';
 end if;
end $$;
-- Deployment operator must set ppm.forum_admin_id within this transaction.
insert into public.ppm_forum_admins(user_id)
select id from auth.users
where id = nullif(current_setting('ppm.forum_admin_id',true),'')::uuid
and not coalesce(is_anonymous,false);
do $$
begin
 if (select count(*) from public.ppm_forum_admins) <> 1 then
   raise exception 'Exactly one registered forum administrator required';
 end if;
end $$;
commit;
