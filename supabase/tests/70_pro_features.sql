\o /dev/null
-- 70. Pro package, weekly recurring bookings, customer stats + blocklist, report, owner onboarding and
--     deposit-free activation (migration 20261213090000, ADR-13 / ADR-14).
-- Fixtures (7xxxxxxx-…):
--   O1 (…a1) owner of V1 (active, key, deposit-free pitch P1 + deposit pitch P1D) and V3 (pending, no key,
--   deposit-free pitch P3) and V4 (pending, no key, deposit pitch P4). O2 (…a2) owner of V2 (active).
--   AD (…ad) admin. C1 (…c1), C2 (…c2) customers. N1 (…e1) customer account that becomes an owner.
insert into auth.users (id, phone, email, raw_user_meta_data) values
  ('70000000-0000-0000-0000-0000000000a1', null, 'pro-o1@example.com', '{"full_name":"Pro Sahip Bir"}'),
  ('70000000-0000-0000-0000-0000000000a2', null, 'pro-o2@example.com', '{"full_name":"Pro Sahip İki"}'),
  ('70000000-0000-0000-0000-0000000000ad', null, 'pro-admin@example.com', '{"full_name":"Pro Admin"}'),
  ('70000000-0000-0000-0000-0000000000c1', '905557770001', null, '{"full_name":"Pro Müşteri Bir"}'),
  ('70000000-0000-0000-0000-0000000000c2', '905557770002', null, '{"full_name":"Pro Müşteri İki"}'),
  ('70000000-0000-0000-0000-0000000000e1', null, 'Yeni.Isletme@Example.com', '{"full_name":"Yeni İşletmeci"}');
update public.profiles set role = 'owner'
 where id in ('70000000-0000-0000-0000-0000000000a1', '70000000-0000-0000-0000-0000000000a2');
update public.profiles set role = 'admin' where id = '70000000-0000-0000-0000-0000000000ad';

insert into public.venues (id, owner_id, name, city, district, status, paytr_submerchant_key) values
  ('71000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-0000000000a1', 'Pro Saha Bir', 'Van', 'İpekyolu', 'active', 'TEST-SM-71'),
  ('71000000-0000-0000-0000-000000000002', '70000000-0000-0000-0000-0000000000a2', 'Pro Saha İki', 'Van', 'Tuşba', 'active', 'TEST-SM-72'),
  ('71000000-0000-0000-0000-000000000003', '70000000-0000-0000-0000-0000000000a1', 'Kaporasız Saha', 'Van', 'Edremit', 'pending', null),
  ('71000000-0000-0000-0000-000000000004', '70000000-0000-0000-0000-0000000000a1', 'Kaporalı Anahtarsız', 'Van', 'Erciş', 'pending', null);
insert into public.venue_hours (venue_id, iso_weekday, open_time, close_time)
select v::uuid, d::smallint, '10:00', '00:00'
  from unnest(array['71000000-0000-0000-0000-000000000001', '71000000-0000-0000-0000-000000000002',
                    '71000000-0000-0000-0000-000000000003']) v, generate_series(1, 7) d;
insert into public.pitches (id, venue_id, name, hourly_price_kurus, deposit_kurus) values
  ('72000000-0000-0000-0000-000000000001', '71000000-0000-0000-0000-000000000001', 'P1',  250000, 0),
  ('72000000-0000-0000-0000-0000000000d1', '71000000-0000-0000-0000-000000000001', 'P1D', 250000, 50000),
  ('72000000-0000-0000-0000-000000000002', '71000000-0000-0000-0000-000000000002', 'P2',  250000, 0),
  ('72000000-0000-0000-0000-000000000003', '71000000-0000-0000-0000-000000000003', 'P3',  250000, 0),
  ('72000000-0000-0000-0000-000000000004', '71000000-0000-0000-0000-000000000004', 'P4',  250000, 50000);

create function pg_temp.slot(d int, h int) returns timestamptz language sql stable as $$
  select (((now() at time zone 'Europe/Istanbul')::date + d) + make_time(h, 0, 0)) at time zone 'Europe/Istanbul'
$$;

-- Runs p_sql as authenticated p_uid (JWT aal2). Keeps side effects unless p_rollback.
-- Returns the single value (mode 'v'), 'ok <rows>' (mode 'x'), or 'ERR <message>'.
create function pg_temp.as_user(p_uid uuid, p_mode text, p_sql text, p_rollback boolean default false)
returns text language plpgsql as $$
declare r text; n bigint; msg text;
begin
  begin
    perform set_config('request.jwt.claim.sub', p_uid::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);
    begin
      if p_mode = 'v' then execute p_sql into r; r := coalesce(r, '<null>');
      else execute p_sql; get diagnostics n = row_count; r := 'ok ' || n; end if;
    exception when others then
      get stacked diagnostics msg = message_text;
      r := 'ERR ' || msg;
    end;
    perform set_config('role', 'postgres', true);
    perform set_config('request.jwt.claim.sub', '', true);
    if p_rollback then raise exception using errcode = 'ZX999', message = 'rollback'; end if;
  exception when sqlstate 'ZX999' then
    perform set_config('role', 'postgres', true);
  end;
  return r;
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70a. Free plan: Pro features refused, existing features unchanged, plan not readable/writable directly
-- ---------------------------------------------------------------------------------------------------
do $$
declare o1 uuid := '70000000-0000-0000-0000-0000000000a1'; r text;
begin
  r := pg_temp.as_user(o1, 'v', $q$select plan || '/' || has_pro from public.owner_get_plan('71000000-0000-0000-0000-000000000001')$q$);
  assert r = 'free/false', '70a get_plan: ' || r;
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_create_booking_series('72000000-0000-0000-0000-000000000001', %L, 60, 4, 'Salı Takımı')$q$, pg_temp.slot(3, 21)));
  assert r = 'ERR pro_required', '70a series on free: ' || r;
  r := pg_temp.as_user(o1, 'v', $q$select count(*) from public.owner_customer_stats('71000000-0000-0000-0000-000000000001')$q$);
  assert r = 'ERR pro_required', '70a stats on free: ' || r;
  r := pg_temp.as_user(o1, 'v', $q$select public.owner_venue_report('71000000-0000-0000-0000-000000000001', current_date, current_date + 6)$q$);
  assert r = 'ERR pro_required', '70a report on free: ' || r;
  r := pg_temp.as_user(o1, 'v', $q$select public.owner_block_customer('71000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-0000000000c1')$q$);
  assert r = 'ERR pro_required', '70a block on free: ' || r;
  -- Free features still work.
  r := pg_temp.as_user(o1, 'v', format($q$select status from public.owner_create_manual_booking('72000000-0000-0000-0000-000000000001', %L, %L)$q$, pg_temp.slot(2, 20), pg_temp.slot(2, 21)), true);
  assert r = 'confirmed', '70a manual booking on free: ' || r;
  -- Plan columns: no direct read or write.
  r := pg_temp.as_user(o1, 'v', $q$select plan from public.venues where id = '71000000-0000-0000-0000-000000000001'$q$, true);
  assert r like 'ERR permission denied%', '70a owner reads plan column: ' || r;
  r := pg_temp.as_user(o1, 'x', $q$update public.venues set plan = 'pro' where id = '71000000-0000-0000-0000-000000000001'$q$, true);
  assert r like 'ERR permission denied%', '70a owner writes plan column: ' || r;
  r := pg_temp.as_user(o1, 'v', $q$select plan from public.admin_set_venue_plan('71000000-0000-0000-0000-000000000001', 'pro')$q$, true);
  assert r = 'ERR forbidden', '70a owner self-upgrades: ' || r;
  raise notice 'ok 70a free plan: Pro features refused, plan locked';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70b. Admin grants Pro (audited); weekly series skips a taken week and keeps venue-local wall time
-- ---------------------------------------------------------------------------------------------------
do $$
declare ad uuid := '70000000-0000-0000-0000-0000000000ad'; o1 uuid := '70000000-0000-0000-0000-0000000000a1';
        r text; j jsonb;
begin
  r := pg_temp.as_user(ad, 'v', format($q$select plan from public.admin_set_venue_plan('71000000-0000-0000-0000-000000000001', 'pro', %L)$q$, now() + interval '90 days'));
  assert r = 'pro', '70b admin sets pro: ' || r;
  assert (select count(*) from public.audit_log where row_id = '71000000-0000-0000-0000-000000000001' and action = 'PLAN') = 1, '70b audit row';
  r := pg_temp.as_user(ad, 'v', format($q$select 1 from public.admin_set_venue_plan('71000000-0000-0000-0000-000000000001', 'pro', %L)$q$, now() - interval '1 day'), true);
  assert r = 'ERR invalid_expiry', '70b past expiry: ' || r;

  -- Week 3 (index 2) is already taken by a phone booking.
  perform pg_temp.as_user(o1, 'v', format($q$select 1 from public.owner_create_manual_booking('72000000-0000-0000-0000-000000000001', %L, %L)$q$, pg_temp.slot(17, 21), pg_temp.slot(17, 22)));
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_create_booking_series('72000000-0000-0000-0000-000000000001', %L, 60, 4, 'Salı Takımı', '0555 111 22 33', 'abone')::text$q$, pg_temp.slot(3, 21)));
  j := r::jsonb;
  assert (j ->> 'created')::int = 3, '70b created: ' || r;
  assert jsonb_array_length(j -> 'skipped') = 1 and j -> 'skipped' -> 0 ->> 'reason' = 'slot_taken', '70b skipped: ' || r;
  assert (select count(*) from public.bookings where series_id = (j ->> 'series_id')::uuid) = 3, '70b series_id set';
  assert (select count(distinct (starts_at at time zone 'Europe/Istanbul')::time) from public.bookings
           where series_id = (j ->> 'series_id')::uuid) = 1, '70b same local time';
  assert (select bool_and(customer_name = 'Salı Takımı' and source = 'manual' and status = 'confirmed')
            from public.bookings where series_id = (j ->> 'series_id')::uuid), '70b booking fields';
  -- All weeks taken → nothing created, no empty series left behind.
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_create_booking_series('72000000-0000-0000-0000-000000000001', %L, 60, 1, 'Çakışan')::text$q$, pg_temp.slot(3, 21)));
  assert r = 'ERR no_slots_available', '70b all taken: ' || r;
  assert (select count(*) from public.booking_series where customer_name = 'Çakışan') = 0, '70b no empty series';
  -- Validation.
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_create_booking_series('72000000-0000-0000-0000-000000000001', %L, 60, 27, 'X')::text$q$, pg_temp.slot(4, 21)), true);
  assert r = 'ERR invalid_weeks', '70b weeks: ' || r;
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_create_booking_series('72000000-0000-0000-0000-000000000001', %L, 60, 2, '  ')::text$q$, pg_temp.slot(4, 21)), true);
  assert r = 'ERR customer_name_required', '70b name: ' || r;
  raise notice 'ok 70b Pro granted (audited); weekly series created, taken week skipped';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70c. List and cancel a series; other owners and customers cannot touch it
-- ---------------------------------------------------------------------------------------------------
do $$
declare o1 uuid := '70000000-0000-0000-0000-0000000000a1'; o2 uuid := '70000000-0000-0000-0000-0000000000a2';
        c1 uuid := '70000000-0000-0000-0000-0000000000c1'; s uuid; r text;
begin
  select id into s from public.booking_series where customer_name = 'Salı Takımı';
  r := pg_temp.as_user(o1, 'v', $q$select upcoming from public.owner_list_booking_series('71000000-0000-0000-0000-000000000001') where customer_name = 'Salı Takımı'$q$);
  assert r = '3', '70c upcoming: ' || r;
  r := pg_temp.as_user(o2, 'v', format($q$select public.owner_cancel_booking_series(%L)$q$, s), true);
  assert r = 'ERR forbidden', '70c other owner cancels: ' || r;
  r := pg_temp.as_user(o2, 'v', $q$select count(*) from public.owner_list_booking_series('71000000-0000-0000-0000-000000000001')$q$, true);
  assert r = 'ERR forbidden', '70c other owner lists: ' || r;
  r := pg_temp.as_user(c1, 'v', 'select count(*) from public.booking_series', true);
  assert r like 'ERR permission denied%', '70c customer reads table: ' || r;
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_cancel_booking_series(%L)$q$, s));
  assert r = '3', '70c cancelled: ' || r;
  assert (select cancelled_at is not null from public.booking_series where id = s), '70c series marked';
  raise notice 'ok 70c series listed and cancelled; isolated from other users';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70d. Customer stats + blocklist; blocked customer cannot book online; expiry turns Pro off
-- ---------------------------------------------------------------------------------------------------
do $$
declare o1 uuid := '70000000-0000-0000-0000-0000000000a1'; c1 uuid := '70000000-0000-0000-0000-0000000000c1';
        c2 uuid := '70000000-0000-0000-0000-0000000000c2'; r text;
begin
  -- C1: one past no-show and one past completed app booking at V1.
  insert into public.bookings (pitch_id, venue_id, user_id, source, status, starts_at, ends_at, price_kurus, confirmed_at)
  values ('72000000-0000-0000-0000-000000000001', '71000000-0000-0000-0000-000000000001', c1, 'app', 'no_show',
          pg_temp.slot(-10, 20), pg_temp.slot(-10, 21), 250000, now() - interval '11 days'),
         ('72000000-0000-0000-0000-000000000001', '71000000-0000-0000-0000-000000000001', c1, 'app', 'completed',
          pg_temp.slot(-3, 20), pg_temp.slot(-3, 21), 250000, now() - interval '4 days');
  r := pg_temp.as_user(o1, 'v', $q$select full_name || '|' || bookings || '|' || no_show || '|' || completed || '|' || blocked
                                     from public.owner_customer_stats('71000000-0000-0000-0000-000000000001') where is_app$q$);
  assert r = 'Pro Müşteri Bir|2|1|1|false', '70d stats app: ' || r;
  r := pg_temp.as_user(o1, 'v', $q$select count(*) from public.owner_customer_stats('71000000-0000-0000-0000-000000000001') where not is_app$q$);
  assert r::int >= 1, '70d stats manual customers: ' || r;

  -- Cannot block someone who never booked here (no phone-number probing).
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_block_customer('71000000-0000-0000-0000-000000000001', %L)$q$, c2), true);
  assert r = 'ERR customer_not_found', '70d block stranger: ' || r;

  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_block_customer('71000000-0000-0000-0000-000000000001', %L, 'iki kez gelmedi')$q$, c1));
  assert r = '', '70d block: ' || r;
  r := pg_temp.as_user(c1, 'v', format($q$select status from public.create_booking_hold('72000000-0000-0000-0000-000000000001', %L)$q$, pg_temp.slot(5, 19)), true);
  assert r = 'ERR customer_blocked', '70d blocked hold: ' || r;
  r := pg_temp.as_user(c1, 'v', format($q$select status from public.create_booking_hold('72000000-0000-0000-0000-000000000002', %L)$q$, pg_temp.slot(5, 19)), true);
  assert r = 'confirmed', '70d block is per venue: ' || r;
  r := pg_temp.as_user(c1, 'v', 'select count(*) from public.venue_customer_blocks', true);
  assert r like 'ERR permission denied%', '70d customer reads blocks: ' || r;

  -- Expired Pro: stats refused, but unblocking still works.
  update public.venues set plan_expires_at = now() - interval '1 minute' where id = '71000000-0000-0000-0000-000000000001';
  r := pg_temp.as_user(o1, 'v', $q$select count(*) from public.owner_customer_stats('71000000-0000-0000-0000-000000000001')$q$, true);
  assert r = 'ERR pro_required', '70d expired: ' || r;
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_unblock_customer('71000000-0000-0000-0000-000000000001', %L)$q$, c1));
  assert r = '', '70d unblock on expired plan: ' || r;
  r := pg_temp.as_user(c1, 'v', format($q$select status from public.create_booking_hold('72000000-0000-0000-0000-000000000001', %L)$q$, pg_temp.slot(5, 19)), true);
  assert r = 'confirmed', '70d unblocked hold: ' || r;
  update public.venues set plan_expires_at = now() + interval '90 days' where id = '71000000-0000-0000-0000-000000000001';
  raise notice 'ok 70d customer stats, blocklist per venue, expiry';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70e. Report numbers
-- ---------------------------------------------------------------------------------------------------
do $$
declare o1 uuid := '70000000-0000-0000-0000-0000000000a1'; r text; j jsonb; d date;
begin
  d := (now() at time zone 'Europe/Istanbul')::date;
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_venue_report('71000000-0000-0000-0000-000000000001', %L, %L)::text$q$, d - 13, d + 20));
  j := r::jsonb;
  -- 34 days × 14 h (10:00–24:00) × 2 active pitches.
  assert (j ->> 'capacity_minutes')::bigint = 34 * 14 * 60 * 2, '70e capacity: ' || r;
  assert (j ->> 'no_show')::int = 1, '70e no_show: ' || r;
  assert (j ->> 'app_bookings')::int = 2 and (j ->> 'manual_bookings')::int >= 1, '70e counts: ' || r;
  assert (j ->> 'booked_minutes')::bigint >= 180, '70e booked: ' || r;
  assert jsonb_array_length(j -> 'by_weekday') = 7, '70e weekdays';
  r := pg_temp.as_user(o1, 'v', format($q$select public.owner_venue_report('71000000-0000-0000-0000-000000000001', %L, %L)::text$q$, d, d + 120), true);
  assert r = 'ERR invalid_range', '70e range limit: ' || r;
  r := pg_temp.as_user('70000000-0000-0000-0000-0000000000a2', 'v', format($q$select public.owner_venue_report('71000000-0000-0000-0000-000000000001', %L, %L)::text$q$, d, d + 6), true);
  assert r = 'ERR forbidden', '70e other owner: ' || r;
  raise notice 'ok 70e report';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70f. Owner onboarding by e-mail
-- ---------------------------------------------------------------------------------------------------
do $$
declare ad uuid := '70000000-0000-0000-0000-0000000000ad'; o1 uuid := '70000000-0000-0000-0000-0000000000a1'; r text;
begin
  r := pg_temp.as_user(o1, 'v', $q$select role from public.admin_grant_owner('yeni.isletme@example.com')$q$, true);
  assert r = 'ERR forbidden', '70f owner grants: ' || r;
  r := pg_temp.as_user(ad, 'v', $q$select role from public.admin_grant_owner('  yeni.isletme@example.com ')$q$);
  assert r = 'owner', '70f granted: ' || r;
  assert (select role from public.profiles where id = '70000000-0000-0000-0000-0000000000e1') = 'owner', '70f role stored';
  assert (select count(*) from public.audit_log where row_id = '70000000-0000-0000-0000-0000000000e1' and action = 'ROLE') = 1, '70f audited';
  r := pg_temp.as_user(ad, 'v', $q$select role from public.admin_grant_owner('pro-admin@example.com')$q$);
  assert r = 'admin', '70f admin untouched: ' || r;
  r := pg_temp.as_user(ad, 'v', $q$select role from public.admin_grant_owner('yok@example.com')$q$, true);
  assert r = 'ERR user_not_found', '70f unknown: ' || r;
  -- Unconfirmed e-mail address cannot become an owner.
  insert into auth.users (id, email, email_confirmed_at) values ('70000000-0000-0000-0000-0000000000e2', 'onaysiz@example.com', null);
  r := pg_temp.as_user(ad, 'v', $q$select role from public.admin_grant_owner('onaysiz@example.com')$q$, true);
  assert r = 'ERR user_not_found', '70f unconfirmed: ' || r;
  raise notice 'ok 70f admin grants owner role by e-mail';
end $$;

-- ---------------------------------------------------------------------------------------------------
-- 70g. Deposit-free venues go live without a PayTR key; deposits still need one (F-03)
-- ---------------------------------------------------------------------------------------------------
do $$
declare ad uuid := '70000000-0000-0000-0000-0000000000ad'; o1 uuid := '70000000-0000-0000-0000-0000000000a1'; r text;
begin
  r := pg_temp.as_user(ad, 'v', $q$select status from public.admin_update_venue('71000000-0000-0000-0000-000000000004', 'active')$q$, true);
  assert r = 'ERR submerchant_key_required', '70g deposit venue without key: ' || r;
  r := pg_temp.as_user(ad, 'v', $q$select status from public.admin_update_venue('71000000-0000-0000-0000-000000000003', 'active')$q$);
  assert r = 'active', '70g deposit-free venue without key: ' || r;
  -- Live keyless venue: owner cannot switch on a deposit, nor add a deposit pitch.
  r := pg_temp.as_user(o1, 'x', $q$update public.pitches set deposit_kurus = 50000 where id = '72000000-0000-0000-0000-000000000003'$q$, true);
  assert r = 'ERR submerchant_key_required', '70g owner sets deposit: ' || r;
  r := pg_temp.as_user(o1, 'x', $q$insert into public.pitches (venue_id, name, hourly_price_kurus, deposit_kurus) values ('71000000-0000-0000-0000-000000000003', 'K', 250000, 10000)$q$, true);
  assert r = 'ERR submerchant_key_required', '70g owner adds deposit pitch: ' || r;
  -- Booking at the deposit-free venue is confirmed immediately.
  r := pg_temp.as_user('70000000-0000-0000-0000-0000000000c2', 'v', format($q$select status from public.create_booking_hold('72000000-0000-0000-0000-000000000003', %L)$q$, pg_temp.slot(6, 20)), true);
  assert r = 'confirmed', '70g deposit-free booking: ' || r;
  raise notice 'ok 70g deposit-free activation without key; deposits still need PayTR';
end $$;
\o
