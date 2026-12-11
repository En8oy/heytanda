-- any default, at any moment, keeps the books balanced
begin;
\ir helpers.psql

create function pg_temp.default_case(p_pos int, p_round int, p_second int) returns boolean language plpgsql as $$
declare t uuid; v_bad uuid; v_ok boolean;
begin
  t := pg_temp.new_tanda(6);
  for r in 1 .. p_round loop perform pg_temp.pay_round(t, r); end loop;
  v_bad := pg_temp.at(t, p_pos);
  perform public.settle_default(t, v_bad);
  -- The second one leaves with the coverage of the first still unpaid.
  if p_second <> p_pos then perform public.settle_default(t, pg_temp.at(t, p_second)); end if;
  for r in 1 .. 6 loop perform pg_temp.pay_round(t, r); end loop;
  perform pg_temp.pay(id) from public.payments where tanda_id = t and kind = 'coverage' and status = 'pending';
  perform pg_temp.pay(id) from public.payments where tanda_id = t and kind = 'recovery' and status = 'pending';
  select bool_and(pg_temp.net(t, profile_id) = 0) and (select status = 'completed' from public.tandas where id = t)
  into v_ok from public.tanda_members where tanda_id = t;
  raise exception using errcode = 'ZZ001', message = v_ok::text;  -- undo this case
exception when sqlstate 'ZZ001' then return sqlerrm::boolean;
end $$;
select is_empty($$
  select a, r, b from generate_series(1, 6) a, generate_series(0, 5) r, generate_series(1, 6) b
  where pg_temp.default_case(a, r, b) is not true
$$, '216 cases with one or two defaults: after settling debts everyone is at zero');

select * from finish();
rollback;
