-- Current public team identities for display across the game.
-- Historical result and finance snapshots remain unchanged.
create or replace function public.get_current_club_name_overrides_v1()
returns table (club_id uuid, base_name text, display_name text)
language sql stable security definer
set search_path = ''
as $$
  with candidates as (
    select i.club_id from public.club_season_identities i where i.is_active
    union
    select c.id from public.clubs c
    join public.club_season_identities i on i.club_id = c.parent_club_id
    where c.club_type = 'developing' and i.is_active
  )
  select d.club_id, d.base_name, d.display_name
  from candidates c
  cross join lateral public.get_club_display_identity_v1(c.club_id) d
  where d.display_name is distinct from d.base_name
    and nullif(d.display_name, '') is not null;
$$;
revoke all on function public.get_current_club_name_overrides_v1() from public;
grant execute on function public.get_current_club_name_overrides_v1() to anon, authenticated, service_role;
