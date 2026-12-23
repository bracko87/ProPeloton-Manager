-- Local review only. Preserve legacy behavior when disabled.
begin;
do $patch$
declare d text; needle text:='and rp.race_id<>p_race_id'; replacement text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if position('private.ppm_travel_resource_reservations_v1' in d)=0 then raise exception 'Travel overlap integration missing'; end if;
 if position('TRAVEL_TERMINAL_OVERLAP_V1' in d)>0 then return; end if;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected overlap anchor'; end if;
 replacement:=needle||'
    -- TRAVEL_TERMINAL_OVERLAP_V1
    and not (
      coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
      and r.status in (''completed'',''cancelled'',''weather_cancelled'')
      and exists(select 1 from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)
    )';
 execute replace(d,needle,replacement);
end
$patch$;
commit;
