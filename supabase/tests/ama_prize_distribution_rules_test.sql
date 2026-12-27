-- Read-only AMA prize configuration regression checks.
-- Behavioural award-generator fixtures are executed on the isolated Supabase branch.
do $$
declare
  v_total numeric;
  v_top_three numeric;
  v_next_seventeen numeric;
  v_finish jsonb;
begin
  select sum(bucket_share_percent) into v_total
  from public.race_prize_bucket_rules where race_class_code='1.AMA';
  if v_total <> 100 then raise exception '1.AMA bucket shares total %, expected 100',v_total; end if;

  select rank_distribution_percent into v_finish
  from public.race_prize_bucket_rules
  where race_class_code='1.AMA' and bucket_key='oneday_finish' and top_n=20;
  if v_finish is null or jsonb_array_length(v_finish) <> 20 then
    raise exception '1.AMA one-day finish distribution must cover exactly 20 ranks';
  end if;

  select bucket_share_percent * (
    select sum((value #>> '{}')::numeric) from jsonb_array_elements(v_finish) with ordinality a(value,ord) where ord<=3
  ) / 100 into v_top_three
  from public.race_prize_bucket_rules
  where race_class_code='1.AMA' and bucket_key='oneday_finish';

  select bucket_share_percent * (
    select sum((value #>> '{}')::numeric) from jsonb_array_elements(v_finish) with ordinality a(value,ord) where ord between 4 and 20
  ) / 100 into v_next_seventeen
  from public.race_prize_bucket_rules
  where race_class_code='1.AMA' and bucket_key='oneday_finish';

  if abs(v_top_three-50) > 0.0001 then raise exception 'AMA top three share is %, expected 50',v_top_three; end if;
  if abs(v_next_seventeen-35) > 0.0001 then raise exception 'AMA places 4-20 share is %, expected 35',v_next_seventeen; end if;

  if not exists(select 1 from public.race_prize_bucket_rules where race_class_code='1.AMA' and bucket_key='final_mountain' and bucket_share_percent=10)
    then raise exception 'AMA one-day mountain bucket must be 10 percent'; end if;
  if not exists(select 1 from public.race_prize_bucket_rules where race_class_code='1.AMA' and bucket_key='final_points' and bucket_share_percent=5)
    then raise exception 'AMA one-day points bucket must be 5 percent'; end if;

  select sum(bucket_share_percent) into v_total
  from public.race_prize_bucket_rules where race_class_code='2.AMA';
  if v_total <> 100 then raise exception '2.AMA bucket shares total %, expected 100',v_total; end if;

  if position('AMA prize fund cannot be reconciled' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA final prize rounding reconciliation is missing'; end if;

  if position('rounding tolerance' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA prize generator must reject non-rounding prize gaps'; end if;

  if position($needle$status = 'pending'$needle$ in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA prize upserts must not modify paid awards'; end if;

  if position('classification_type::text = ''mountain''' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA one-day prize generator must detect missing mountain classification'; end if;

  if position('then 10 else 0 end' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA one-day prize generator must reallocate absent mountain bucket to finishers'; end if;

  if position('classification_type::text = ''points''' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA one-day prize generator must detect missing points classification'; end if;

  if position('then 5 else 0 end' in pg_get_functiondef('public.generate_race_prize_awards_v1(uuid,uuid,boolean)'::regprocedure))=0
    then raise exception 'AMA one-day prize generator must reallocate absent points bucket to finishers'; end if;

  raise notice 'PASS: AMA prize buckets, top-20 split, classification shares and final rounding guard';
end $$;
