-- phone codes
begin;
\ir helpers.psql

update profiles set phone_verified_at = null where id in (pg_temp.uid(1), pg_temp.uid(2));
select is(issue_phone_code(pg_temp.uid(1), 'good'), '+525500000001', 'returns the phone to message');
select throws_ok($$ select issue_phone_code(pg_temp.uid(1), 'x') $$, 'P0001', 'WAIT_A_MINUTE', 'one message per minute');
select is(confirm_phone_code(pg_temp.uid(1), 'bad'), 'wrong', 'a wrong code');
select is(confirm_phone_code(pg_temp.uid(1), 'good'), 'verified', 'the right code');
select is(confirm_phone_code(pg_temp.uid(1), 'good'), 'expired', 'works only once');
select throws_ok($$ select issue_phone_code(pg_temp.uid(1), 'x') $$, 'P0001', 'ALREADY_VERIFIED', 'nothing left to verify');

select issue_phone_code(pg_temp.uid(2), 'good');
select confirm_phone_code(pg_temp.uid(2), 'bad') from generate_series(1, 5);
select is(confirm_phone_code(pg_temp.uid(2), 'good'), 'expired', 'five wrong attempts burn the code');
update phone_codes set last_sent_at = now() - interval '2 min', sent_in_window = 5 where profile_id = pg_temp.uid(2);
select throws_ok($$ select issue_phone_code(pg_temp.uid(2), 'x') $$, 'P0001', 'TOO_MANY_CODES', 'five messages per hour');

update phone_codes set last_sent_at = now() - interval '2 min', sent_in_window = 1 where profile_id = pg_temp.uid(2);
select issue_phone_code(pg_temp.uid(2), 'good');
update profiles set phone = '+525599999999' where id = pg_temp.uid(2);
select is(confirm_phone_code(pg_temp.uid(2), 'good'), 'expired', 'a code for the old phone does not verify the new one');
update profiles set phone = '+525500000001' where id = pg_temp.uid(2);
update phone_codes set last_sent_at = now() - interval '2 min' where profile_id = pg_temp.uid(2);
select throws_ok($$ select issue_phone_code(pg_temp.uid(2), 'x') $$, 'P0001', 'PHONE_TAKEN', 'one verified account per phone');

set local role authenticated;
select throws_ok('select * from phone_codes', '42501', null, 'codes are not readable');
select throws_ok($$ select confirm_phone_code(pg_temp.uid(2), 'x') $$, '42501', null, 'nor confirmable from the client');
reset role;
set local role anon;
select lives_ok($$ select * from invite_info('x') $$, 'an invite can be opened without a session');
reset role;

select * from finish();
rollback;
