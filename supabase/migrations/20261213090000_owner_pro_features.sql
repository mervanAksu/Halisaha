-- Owner "Pro" package (ADR-13) and the Van pilot (ADR-14).
--
--   * venues.plan / plan_expires_at: 'free' | 'pro'. Only admins change it (admin_set_venue_plan, audited).
--     Pro features: weekly recurring bookings, customer list + no-show history + blocklist, occupancy/revenue
--     report. Everything an owner already had stays free.
--   * booking_series + bookings.series_id: weekly fixed bookings ("abone takım") materialised as ordinary
--     manual bookings, so availability, the exclusion constraint and the calendar need no changes.
--   * venue_customer_blocks: an owner can stop a customer from booking their venue online.
--   * admin_grant_owner: give the owner role by e-mail from the panel (no SQL during onboarding).
--   * Deposit-free venues (ADR-9) can go live without a PayTR sub-merchant key. Deposits still require one:
--     activation is refused while an active pitch takes a deposit, and a live keyless venue cannot start
--     taking deposits (F-03 stays closed: no customer money can reach the platform's own account).
--
-- Every new function: security definer, explicit grants, listed in tests/30 (allow-list) and tested in
-- tests/70_pro_features.sql and the attack suite (A108–A121).

-- ---------------------------------------------------------------------------
-- Plan
-- ---------------------------------------------------------------------------
create type public.venue_plan as enum ('free', 'pro');
alter table public.venues
  add column plan            public.venue_plan not null default 'free',
  add column plan_expires_at timestamptz;
-- No column grants: owners and the public cannot read or write these columns directly
-- (venues uses column-level grants since 20261120090600). Owners read them via owner_get_plan.

-- Internal: not callable by clients.
create or replace function public._venue_has_pro(p_venue_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.venues
                  where id = p_venue_id and plan = 'pro'
                    and (plan_expires_at is null or plan_expires_at > now()));
$$;
revoke all on function public._venue_has_pro(uuid) from public, anon, authenticated;

-- Internal: owner (MFA-satisfied) or admin may act on this venue; Pro features additionally need Pro.
create or replace function public._require_venue_access(p_venue_id uuid, p_need_pro boolean) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if not (public.is_venue_owner(p_venue_id) or public.is_admin()) then raise exception 'forbidden'; end if;
  if p_need_pro and not public.is_admin() and not public._venue_has_pro(p_venue_id) then
    raise exception 'pro_required';
  end if;
end $$;
revoke all on function public._require_venue_access(uuid, boolean) from public, anon, authenticated;

create or replace function public.owner_get_plan(p_venue_id uuid)
returns table (plan public.venue_plan, plan_expires_at timestamptz, has_pro boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform public._require_venue_access(p_venue_id, false);
  return query
  select v.plan, v.plan_expires_at, public._venue_has_pro(v.id) from public.venues v where v.id = p_venue_id;
end $$;

create or replace function public.admin_set_venue_plan(
  p_venue_id uuid, p_plan public.venue_plan, p_expires_at timestamptz default null
) returns table (plan public.venue_plan, plan_expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare v_old public.venues;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_plan is null then raise exception 'invalid_plan'; end if;
  if p_expires_at is not null and p_expires_at <= now() then raise exception 'invalid_expiry'; end if;
  select * into v_old from public.venues where id = p_venue_id for update;
  if not found then raise exception 'venue_not_found'; end if;
  update public.venues v
     set plan = p_plan,
         plan_expires_at = case when p_plan = 'pro' then p_expires_at end
   where v.id = p_venue_id;
  insert into public.audit_log (table_name, row_id, action, diff)
  values ('venues', p_venue_id::text, 'PLAN', jsonb_build_object(
    'plan', jsonb_build_array(v_old.plan, p_plan),
    'plan_expires_at', jsonb_build_array(v_old.plan_expires_at, case when p_plan = 'pro' then p_expires_at end)));
  return query select v.plan, v.plan_expires_at from public.venues v where v.id = p_venue_id;
end $$;

-- ---------------------------------------------------------------------------
-- Owner onboarding: admin grants the owner role by e-mail
-- ---------------------------------------------------------------------------
create or replace function public.admin_grant_owner(p_email text)
returns table (user_id uuid, full_name text, email text, role public.app_role)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare v_id uuid; v_role public.app_role;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  -- Only a confirmed address can receive the owner role (red-team RT-3).
  select u.id into v_id from auth.users u
   where lower(u.email) = lower(btrim(p_email)) and u.email_confirmed_at is not null
   order by u.created_at limit 1;
  if v_id is null then raise exception 'user_not_found'; end if;
  select p.role into v_role from public.profiles p where p.id = v_id for update;
  if v_role = 'customer' then
    update public.profiles set role = 'owner' where id = v_id;
    insert into public.audit_log (table_name, row_id, action, diff)
    values ('profiles', v_id::text, 'ROLE', jsonb_build_object('role', jsonb_build_array('customer', 'owner')));
  end if;
  return query select p.id, p.full_name, p.email, p.role from public.profiles p where p.id = v_id;
end $$;

-- ---------------------------------------------------------------------------
-- Deposit-free venues can go live without a PayTR key (replaces 20261121090000 F-03 check)
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_venue(
  p_venue_id uuid, p_status public.venue_status default null,
  p_commission_bps integer default null, p_paytr_submerchant_key text default null
) returns public.venues
language plpgsql security definer set search_path = public as $$
declare v_venue public.venues;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  select * into v_venue from public.venues where id = p_venue_id for update;
  if not found then raise exception 'venue_not_found'; end if;
  if coalesce(p_status, v_venue.status) = 'active'
     and coalesce(nullif(btrim(p_paytr_submerchant_key), ''), v_venue.paytr_submerchant_key) is null
     and exists (select 1 from public.pitches where venue_id = p_venue_id and is_active and deposit_kurus > 0) then
    raise exception 'submerchant_key_required';
  end if;
  update public.venues set
         status = coalesce(p_status, status),
         commission_bps = coalesce(p_commission_bps, commission_bps),
         paytr_submerchant_key = coalesce(nullif(btrim(p_paytr_submerchant_key), ''), paytr_submerchant_key)
   where id = p_venue_id returning * into v_venue;
  return v_venue;
end $$;

-- A live venue without a key cannot start taking deposits (owner edits a pitch or adds one).
create or replace function public.pitches_deposit_needs_key() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_status public.venue_status; v_key text;
begin
  if new.deposit_kurus > 0 and new.is_active then
    -- FOR SHARE waits for a concurrent admin_update_venue (FOR UPDATE), so activation and a deposit change
    -- cannot both pass on stale snapshots (red-team RT-1). create_booking_hold re-checks the key anyway.
    select status, paytr_submerchant_key into v_status, v_key
      from public.venues where id = new.venue_id for share;
    if v_status = 'active' and v_key is null then raise exception 'submerchant_key_required'; end if;
  end if;
  return new;
end $$;
revoke all on function public.pitches_deposit_needs_key() from public, anon, authenticated;
create trigger pitches_deposit_needs_key
  before insert or update of deposit_kurus, is_active, venue_id on public.pitches
  for each row execute function public.pitches_deposit_needs_key();

-- ---------------------------------------------------------------------------
-- Weekly recurring bookings
-- ---------------------------------------------------------------------------
create table public.booking_series (
  id               uuid primary key default gen_random_uuid(),
  venue_id         uuid not null references public.venues (id) on delete cascade,
  pitch_id         uuid not null references public.pitches (id) on delete cascade,
  customer_name    text not null check (char_length(customer_name) between 1 and 80),
  customer_phone   text check (char_length(customer_phone) <= 20),
  note             text check (char_length(note) <= 500),
  iso_weekday      smallint not null check (iso_weekday between 1 and 7),
  local_start      time not null,
  duration_minutes integer not null check (duration_minutes between 30 and 240),
  first_date       date not null,
  weeks            integer not null check (weeks between 1 and 26),
  created_by       uuid default auth.uid(),
  created_at       timestamptz not null default now(),
  cancelled_at     timestamptz
);
create index booking_series_venue_idx on public.booking_series (venue_id);
alter table public.booking_series enable row level security;
revoke all on public.booking_series from anon, authenticated;   -- only through the RPCs below

alter table public.bookings add column series_id uuid references public.booking_series (id) on delete set null;
create index bookings_series_idx on public.bookings (series_id) where series_id is not null;
grant select (series_id) on public.bookings to authenticated;    -- owners see it through bookings_select_owner

create or replace function public.owner_create_booking_series(
  p_pitch_id uuid, p_first_starts_at timestamptz, p_duration_minutes integer, p_weeks integer,
  p_customer_name text, p_customer_phone text default null, p_note text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_pitch   public.pitches;
  v_series  uuid;
  v_local   timestamp;
  v_start   timestamptz;
  v_booking public.bookings;
  v_created integer := 0;
  v_skipped jsonb := '[]'::jsonb;
  v_msg     text;
begin
  select * into v_pitch from public.pitches where id = p_pitch_id;
  if not found then raise exception 'forbidden'; end if;
  perform public._require_venue_access(v_pitch.venue_id, true);
  if p_weeks is null or p_weeks not between 1 and 26 then raise exception 'invalid_weeks'; end if;
  if p_duration_minutes is null or p_duration_minutes not between 30 and 240 then raise exception 'invalid_range'; end if;
  if nullif(btrim(p_customer_name), '') is null then raise exception 'customer_name_required'; end if;
  if p_first_starts_at is null or p_first_starts_at < now() - interval '1 hour' then raise exception 'slot_in_past'; end if;

  v_local := p_first_starts_at at time zone 'Europe/Istanbul';
  insert into public.booking_series (venue_id, pitch_id, customer_name, customer_phone, note, iso_weekday,
                                     local_start, duration_minutes, first_date, weeks)
  values (v_pitch.venue_id, v_pitch.id, left(btrim(p_customer_name), 80), left(p_customer_phone, 20),
          left(p_note, 500), extract(isodow from v_local)::smallint, v_local::time, p_duration_minutes,
          v_local::date, p_weeks)
  returning id into v_series;

  for i in 0 .. p_weeks - 1 loop
    -- Same wall-clock time every week in venue-local time.
    v_start := (v_local + make_interval(days => 7 * i)) at time zone 'Europe/Istanbul';
    begin
      v_booking := public.owner_create_manual_booking(
        v_pitch.id, v_start, v_start + make_interval(mins => p_duration_minutes), 'manual',
        p_customer_name, p_customer_phone, p_note);
      update public.bookings set series_id = v_series where id = v_booking.id;
      v_created := v_created + 1;
    exception when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg not in ('slot_taken', 'slot_in_past', 'too_far_ahead') then raise; end if;
      v_skipped := v_skipped || jsonb_build_object('starts_at', v_start, 'reason', v_msg);
    end;
  end loop;

  if v_created = 0 then raise exception 'no_slots_available'; end if;   -- rolls the empty series back
  return jsonb_build_object('series_id', v_series, 'created', v_created, 'skipped', v_skipped);
end $$;

-- Cancels every future booking of the series. Not gated by Pro: an owner whose plan ended can still clean up.
create or replace function public.owner_cancel_booking_series(p_series_id uuid, p_reason text default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_series public.booking_series; v_count integer;
begin
  select * into v_series from public.booking_series where id = p_series_id for update;
  if not found then raise exception 'forbidden'; end if;
  perform public._require_venue_access(v_series.venue_id, false);
  update public.bookings
     set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(),
         cancel_reason = coalesce(left(p_reason, 300), 'series_cancelled')
   where series_id = p_series_id and status = 'confirmed' and source = 'manual' and starts_at > now();
  get diagnostics v_count = row_count;
  update public.booking_series set cancelled_at = coalesce(cancelled_at, now()) where id = p_series_id;
  return v_count;
end $$;

create or replace function public.owner_list_booking_series(p_venue_id uuid)
returns table (id uuid, pitch_id uuid, pitch_name text, customer_name text, customer_phone text, note text,
               iso_weekday smallint, local_start time, duration_minutes integer, first_date date, weeks integer,
               cancelled_at timestamptz, upcoming integer, next_starts_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform public._require_venue_access(p_venue_id, false);
  return query
  select s.id, s.pitch_id, p.name, s.customer_name, s.customer_phone, s.note, s.iso_weekday, s.local_start,
         s.duration_minutes, s.first_date, s.weeks, s.cancelled_at,
         (select count(*)::integer from public.bookings b
           where b.series_id = s.id and b.status = 'confirmed' and b.starts_at > now()),
         (select min(b.starts_at) from public.bookings b
           where b.series_id = s.id and b.status = 'confirmed' and b.starts_at > now())
    from public.booking_series s join public.pitches p on p.id = s.pitch_id
   where s.venue_id = p_venue_id
   order by s.cancelled_at nulls first, s.iso_weekday, s.local_start;
end $$;

-- ---------------------------------------------------------------------------
-- Customers: history, no-shows, blocklist
-- ---------------------------------------------------------------------------
create table public.venue_customer_blocks (
  venue_id   uuid not null references public.venues (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  reason     text check (char_length(reason) <= 300),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (venue_id, user_id)
);
alter table public.venue_customer_blocks enable row level security;
revoke all on public.venue_customer_blocks from anon, authenticated;   -- only through the RPCs below

-- App customers are grouped by account; owner-entered (manual) customers by phone, else by name.
-- Names/phones of app customers follow the F-04 rule of owner_customer_contacts: only customers with a real
-- (confirmed) booking at one of the caller's venues in the last 180 days are identified.
create or replace function public.owner_customer_stats(p_venue_id uuid)
returns table (customer_key text, user_id uuid, full_name text, phone text, is_app boolean,
               bookings integer, completed integer, no_show integer, cancelled integer,
               last_starts_at timestamptz, blocked boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform public._require_venue_access(p_venue_id, true);
  return query
  with b as (
    select bk.*,
           case when bk.source = 'app' then 'u:' || bk.user_id::text
                when nullif(regexp_replace(coalesce(bk.customer_phone, ''), '\D', '', 'g'), '') is not null
                  then 'p:' || right(regexp_replace(bk.customer_phone, '\D', '', 'g'), 10)
                else 'n:' || lower(btrim(coalesce(bk.customer_name, '')))
           end as k
      from public.bookings bk
     where bk.venue_id = p_venue_id
       and bk.source in ('app', 'manual')
       and bk.starts_at > now() - interval '365 days'
       and bk.status in ('confirmed', 'completed', 'no_show', 'cancelled')
       and (bk.source <> 'app' or bk.user_id is not null)
       and (bk.source <> 'manual' or nullif(btrim(coalesce(bk.customer_name, '')), '') is not null
                                  or nullif(btrim(coalesce(bk.customer_phone, '')), '') is not null)
  ), g as (
    select b.k,
           (array_agg(b.user_id) filter (where b.user_id is not null))[1] as uid,
           (array_agg(b.customer_name order by b.starts_at desc) filter (where b.customer_name is not null))[1] as m_name,
           (array_agg(b.customer_phone order by b.starts_at desc) filter (where b.customer_phone is not null))[1] as m_phone,
           bool_or(b.source = 'app') as app,
           count(*) filter (where b.status <> 'cancelled')::integer as n,
           count(*) filter (where b.status = 'completed')::integer as n_done,
           count(*) filter (where b.status = 'no_show')::integer as n_noshow,
           count(*) filter (where b.status = 'cancelled')::integer as n_cancel,
           max(b.starts_at) as last_at,
           bool_or(b.source = 'app' and b.confirmed_at is not null and b.starts_at > now() - interval '180 days') as reachable
      from b group by b.k
  )
  select g.k, g.uid,
         case when g.app then (case when g.reachable then pr.full_name end) else g.m_name end,
         case when g.app then (case when g.reachable then pr.phone end) else g.m_phone end,
         g.app, g.n, g.n_done, g.n_noshow, g.n_cancel, g.last_at,
         exists (select 1 from public.venue_customer_blocks cb where cb.venue_id = p_venue_id and cb.user_id = g.uid)
    from g left join public.profiles pr on g.app and pr.id = g.uid
   order by g.n_noshow desc, g.n desc, g.last_at desc
   limit 500;
end $$;

-- Only customers who have booked this venue through the app can be blocked (blocking by phone would let an
-- owner probe which phone numbers have accounts).
create or replace function public.owner_block_customer(p_venue_id uuid, p_user_id uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._require_venue_access(p_venue_id, true);
  if not exists (select 1 from public.bookings
                  where venue_id = p_venue_id and user_id = p_user_id and source = 'app') then
    raise exception 'customer_not_found';
  end if;
  insert into public.venue_customer_blocks (venue_id, user_id, reason)
  values (p_venue_id, p_user_id, left(p_reason, 300))
  on conflict (venue_id, user_id) do update set reason = excluded.reason;
end $$;

-- Unblocking is not gated by Pro.
create or replace function public.owner_unblock_customer(p_venue_id uuid, p_user_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._require_venue_access(p_venue_id, false);
  delete from public.venue_customer_blocks where venue_id = p_venue_id and user_id = p_user_id;
end $$;

-- create_booking_hold: same body as 20261121090000 plus the blocklist check.
create or replace function public.create_booking_hold(p_pitch_id uuid, p_starts_at timestamptz)
returns public.bookings
language plpgsql security definer set search_path = public as $$
declare
  v_uid     uuid := auth.uid();
  v_pitch   public.pitches;
  v_venue   public.venues;
  v_booking public.bookings;
  v_price   integer;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  perform pg_advisory_xact_lock(hashtext('hold:' || v_uid::text));

  select * into v_pitch from public.pitches where id = p_pitch_id and is_active;
  if not found then raise exception 'pitch_not_found'; end if;
  select * into v_venue from public.venues where id = v_pitch.venue_id and status = 'active';
  if not found then raise exception 'pitch_not_found'; end if;
  -- Deposits must flow through the PayTR marketplace split (6493): never to the platform's own account.
  if v_pitch.deposit_kurus > 0 and v_venue.paytr_submerchant_key is null then raise exception 'pitch_not_found'; end if;
  if exists (select 1 from public.venue_customer_blocks where venue_id = v_venue.id and user_id = v_uid) then
    raise exception 'customer_blocked';
  end if;

  if p_starts_at <= now() + interval '15 minutes' then raise exception 'slot_in_past'; end if;
  if p_starts_at > now() + interval '30 days' then raise exception 'too_far_ahead'; end if;
  if not public._is_valid_slot(p_pitch_id, p_starts_at) then raise exception 'outside_opening_hours'; end if;

  perform public.expire_stale_holds();

  if (select count(*) from public.bookings where user_id = v_uid and status = 'pending_payment') >= 2 then
    raise exception 'too_many_pending_holds';
  end if;
  if (select count(*) from public.bookings where user_id = v_uid and source = 'app'
        and status in ('pending_payment', 'confirmed') and ends_at > now()) >= 4 then
    raise exception 'too_many_active_bookings';
  end if;
  if (select count(*) from public.bookings where user_id = v_uid and source = 'app'
        and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'too_many_recent_holds';
  end if;

  v_price := (v_pitch.hourly_price_kurus * v_pitch.slot_minutes / 60)::integer;
  begin
    insert into public.bookings (pitch_id, venue_id, user_id, source, status, starts_at, ends_at,
                                 price_kurus, deposit_kurus, commission_kurus, hold_expires_at, cancellation_window_hours)
    values (v_pitch.id, v_venue.id, v_uid, 'app', 'pending_payment', p_starts_at,
            p_starts_at + make_interval(mins => v_pitch.slot_minutes),
            v_price, v_pitch.deposit_kurus,
            (v_pitch.deposit_kurus::bigint * v_venue.commission_bps / 10000)::integer,
            now() + interval '10 minutes', v_venue.cancellation_window_hours)
    returning * into v_booking;
  exception when exclusion_violation then
    raise exception 'slot_taken';
  end;

  if v_booking.deposit_kurus = 0 then
    update public.bookings set status = 'confirmed', hold_expires_at = null, confirmed_at = now()
     where id = v_booking.id returning * into v_booking;
  end if;
  v_booking.commission_kurus := null;
  return v_booking;
end $$;

-- ---------------------------------------------------------------------------
-- Report: occupancy, estimated revenue, no-shows (Pro)
-- ---------------------------------------------------------------------------
-- Capacity = opening minutes of every active pitch on every day of the range. Booked = app + manual bookings
-- that took place or are still confirmed (closed "block" slots are reported separately, not as revenue).
-- Estimated revenue = full price of confirmed + completed bookings (the remainder is paid at the venue, so
-- this is an estimate, not a ledger).
create or replace function public.owner_venue_report(p_venue_id uuid, p_from date, p_to date)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_result jsonb;
begin
  perform public._require_venue_access(p_venue_id, true);
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 92 then raise exception 'invalid_range'; end if;

  with days as (
    select d::date as day, extract(isodow from d)::smallint as dow
      from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') d
  ), cap as (
    select dy.dow,
           sum(case when h.close_time > h.open_time
                    then extract(epoch from (h.close_time - h.open_time)) / 60
                    else 1440 - extract(epoch from (h.open_time - h.close_time)) / 60 end)::bigint as minutes
      from days dy
      join public.venue_hours h on h.venue_id = p_venue_id and h.iso_weekday = dy.dow
      cross join (select 1 from public.pitches where venue_id = p_venue_id and is_active) p
     group by dy.dow
  ), bk as (
    select b.*, extract(isodow from (b.starts_at at time zone 'Europe/Istanbul'))::smallint as dow,
           extract(epoch from (b.ends_at - b.starts_at)) / 60 as minutes
      from public.bookings b
     where b.venue_id = p_venue_id
       and (b.starts_at at time zone 'Europe/Istanbul')::date between p_from and p_to
  ), by_dow as (
    select x.dow,
           coalesce(c.minutes, 0) as capacity,
           coalesce((select sum(minutes) from bk where bk.dow = x.dow and bk.source in ('app', 'manual')
                       and bk.status in ('confirmed', 'completed', 'no_show')), 0)::bigint as booked
      from generate_series(1, 7) x(dow) left join cap c on c.dow = x.dow
  )
  select jsonb_build_object(
    'from', p_from, 'to', p_to,
    'capacity_minutes', (select coalesce(sum(capacity), 0) from by_dow),
    'booked_minutes',   (select coalesce(sum(booked), 0) from by_dow),
    'blocked_minutes',  (select coalesce(sum(minutes), 0)::bigint from bk where source = 'block' and status in ('confirmed', 'completed')),
    'revenue_kurus',    (select coalesce(sum(price_kurus), 0)::bigint from bk
                          where source in ('app', 'manual') and status in ('confirmed', 'completed')),
    'deposit_kurus',    (select coalesce(sum(deposit_kurus), 0)::bigint from bk
                          where source = 'app' and status in ('confirmed', 'completed', 'no_show') and confirmed_at is not null),
    'app_bookings',     (select count(*) from bk where source = 'app' and status in ('confirmed', 'completed', 'no_show')),
    'manual_bookings',  (select count(*) from bk where source = 'manual' and status in ('confirmed', 'completed', 'no_show')),
    'series_bookings',  (select count(*) from bk where series_id is not null and status in ('confirmed', 'completed', 'no_show')),
    'no_show',          (select count(*) from bk where status = 'no_show'),
    'cancelled',        (select count(*) from bk where source in ('app', 'manual') and status = 'cancelled'),
    'by_weekday',       (select jsonb_agg(jsonb_build_object('iso_weekday', dow, 'capacity_minutes', capacity,
                                                             'booked_minutes', booked) order by dow) from by_dow)
  ) into v_result;
  return v_result;
end $$;

-- ---------------------------------------------------------------------------
-- Grants (Supabase grants EXECUTE to anon/authenticated by default: revoke everything, then allow)
-- ---------------------------------------------------------------------------
revoke all on function
  public.owner_get_plan(uuid),
  public.admin_set_venue_plan(uuid, public.venue_plan, timestamptz),
  public.admin_grant_owner(text),
  public.owner_create_booking_series(uuid, timestamptz, integer, integer, text, text, text),
  public.owner_cancel_booking_series(uuid, text),
  public.owner_list_booking_series(uuid),
  public.owner_customer_stats(uuid),
  public.owner_block_customer(uuid, uuid, text),
  public.owner_unblock_customer(uuid, uuid),
  public.owner_venue_report(uuid, date, date)
from public, anon, authenticated;
grant execute on function
  public.owner_get_plan(uuid),
  public.admin_set_venue_plan(uuid, public.venue_plan, timestamptz),
  public.admin_grant_owner(text),
  public.owner_create_booking_series(uuid, timestamptz, integer, integer, text, text, text),
  public.owner_cancel_booking_series(uuid, text),
  public.owner_list_booking_series(uuid),
  public.owner_customer_stats(uuid),
  public.owner_block_customer(uuid, uuid, text),
  public.owner_unblock_customer(uuid, uuid),
  public.owner_venue_report(uuid, date, date)
to authenticated;
-- create_booking_hold and admin_update_venue keep their grants (create or replace).
