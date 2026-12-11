-- transfers
begin;
\ir helpers.psql

create temp table ctx as select pg_temp.new_tanda(4) as tanda;
create temp table one as select id from payments where tanda_id = (select tanda from ctx) and round = 1 limit 1;
insert into charges (payment_id, payout_account_id, pey_id, channel, expires_at)
  select o.id, a.id, 'qr1', 'qr', now() from one o join payments p on p.id = o.id join payout_accounts a on a.profile_id = p.payee_id;
select is(record_transfer('qr1', 't1', 20000), 'applied', 'the transfer is applied');
select is(record_transfer('qr1', 't1', 20000), 'duplicate', 'the same notice twice changes nothing');
select is(record_transfer('qr1', 't2', 20000), 'surplus', 'a second transfer on the same QR is a surplus');
select is(record_transfer('other', 't3', 20000), 'unknown', 'an unknown charge is ignored');
select throws_ok($$ select * from prepare_charge((select id from one), (select payer_id from payments where id = (select id from one))) $$, 'P0001', 'PAYMENT_CLOSED', 'a paid payment cannot be charged again');

select * from finish();
rollback;
