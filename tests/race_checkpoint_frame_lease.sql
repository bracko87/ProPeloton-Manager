begin;
do $$ begin
 if current_database() <> 'ppm_race_recovery_test' then raise exception 'Wrong database'; end if;
end $$;
create temporary table recovery_frame_fixture(id integer primary key, lease text, cursor_pos integer, checkpoint jsonb);
insert into recovery_frame_fixture values(1,'lease-a',0,'[{"id":0},{"id":1},{"id":2}]');
create function pg_temp.save_frame_batch(p_lease text,p_cursor integer,p_frames jsonb) returns boolean language plpgsql as $$
declare r recovery_frame_fixture%rowtype; n integer; patched jsonb;
begin
 select * into r from recovery_frame_fixture where id=1 for update;
 if r.lease is distinct from p_lease or r.cursor_pos is distinct from p_cursor then return false; end if;
 if jsonb_typeof(p_frames) is distinct from 'array' then raise exception 'Invalid frames'; end if;
 n:=jsonb_array_length(p_frames);
 if n<1 or n>16 or p_cursor<0 or p_cursor+n>jsonb_array_length(r.checkpoint) then raise exception 'Invalid range'; end if;
 select jsonb_agg(case when ord-1>=p_cursor and ord-1<p_cursor+n then p_frames->(ord::integer-1-p_cursor) else frame end order by ord) into patched from jsonb_array_elements(r.checkpoint) with ordinality x(frame,ord);
 update recovery_frame_fixture set checkpoint=patched,cursor_pos=p_cursor+n,lease=null where id=1;
 return true;
end $$;
do $$
begin
 if pg_temp.save_frame_batch('stale',0,'[{}]') then raise exception 'Stale lease accepted'; end if;
 if not pg_temp.save_frame_batch('lease-a',0,'[{"id":0,"updated":true}]') then raise exception 'Valid batch rejected'; end if;
 if pg_temp.save_frame_batch('lease-a',0,'[{}]') then raise exception 'Duplicate accepted'; end if;
 update recovery_frame_fixture set lease='lease-b' where id=1;
 if pg_temp.save_frame_batch('lease-b',0,'[{}]') then raise exception 'Stale cursor accepted'; end if;
 if not pg_temp.save_frame_batch('lease-b',1,'[{"id":1,"updated":true}]') then raise exception 'Resume failed'; end if;
 if not exists(select 1 from recovery_frame_fixture where cursor_pos=2 and lease is null and checkpoint='[{"id":0,"updated":true},{"id":1,"updated":true},{"id":2}]'::jsonb) then raise exception 'Atomic state mismatch'; end if;
 raise notice 'PASS lease fencing, cursor fencing, duplicate rejection and resume';
end $$;
rollback;
