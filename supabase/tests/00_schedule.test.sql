-- schedule, every size
begin;
\ir helpers.psql

select is_empty($$
  select n, round from generate_series(4, 20, 2) n cross join lateral tanda_schedule(n)
  group by n, round having count(*) <> n - 2 or count(distinct payer_position) <> n - 2 or count(distinct payee_position) <> 2
$$, 'each round: everyone but the two receivers makes exactly one payment');
select is_empty($$
  select n, payer_position, payee_position from generate_series(4, 20, 2) n cross join lateral tanda_schedule(n)
  group by 1, 2, 3 having count(*) <> 1 or payer_position = payee_position
$$, 'nobody pays the same person twice or themselves');
select is_empty($$
  select n, payee_position, round from generate_series(4, 20, 2) n cross join lateral tanda_schedule(n)
  group by 1, 2, 3 having count(*) <> (n - 2) / 2
$$, 'every member collects exactly half the pot each time');
select is((select count(*) from tanda_schedule(10)), 80::bigint, '10 people: 80 payments');

create temp table exposure as
select n, pos, max(owed) as worst, (array_agg(owed order by round desc))[1] as final from (
  select n, pos, r as round,
    (select count(*) from tanda_schedule(n) s where s.payee_position = pos and s.round <= r)
    - (select count(*) from tanda_schedule(n) s where s.payer_position = pos and s.round <= r) as owed
  from generate_series(4, 20, 2) n, generate_series(1, n) pos, generate_series(1, n) r) x group by n, pos;
select is_empty($$ select * from exposure where final <> 0 $$, 'everyone ends even');
select is((select max(worst) from exposure where n = 10), 4::bigint, '10 people: nobody can owe more than 4 quotas (9 in a classic tanda)');
select is_empty($$ select * from exposure where pos in (n / 2, n) and worst > 0 $$, 'the last pair never owes anything');

select * from finish();
rollback;
