begin;
create function public.ppm_blog_publish_release_v1(p_expected_previous integer, p_title text, p_body text)
returns integer language plpgsql security invoker set search_path = '' as $$
declare v_previous integer;
begin
  lock table public.ppm_blog_entries in share row exclusive mode;
  select max(update_number) into v_previous from public.ppm_blog_entries;
  if v_previous is distinct from p_expected_previous then
    raise exception 'Release baseline changed; review ledger before publishing';
  end if;
  if nullif(btrim(p_title),'') is null or nullif(btrim(p_body),'') is null then
    raise exception 'Release title and body are required';
  end if;
  insert into public.ppm_blog_entries(update_number,title,body)
  values(v_previous+1,p_title,p_body);
  return v_previous+1;
end;
$$;
revoke all on function public.ppm_blog_publish_release_v1(integer,text,text) from public, anon, authenticated;
commit;
-- Run separately ONLY after deployment approval and successful verification:
-- select public.ppm_blog_publish_release_v1(63,'Introducing the Blog','Game news and updates now appear in the Blog, with release versions and independent unread notifications.');
