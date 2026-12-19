\o /dev/null
-- 80. Venue photo labels (migration 20261219090000).
insert into auth.users (id, email, raw_user_meta_data) values
  ('80000000-0000-0000-0000-0000000000a1', 'foto-o1@example.com', '{"full_name":"Foto Sahip"}'),
  ('80000000-0000-0000-0000-0000000000a2', 'foto-o2@example.com', '{"full_name":"Foto Başka"}');
update public.profiles set role = 'owner' where id::text like '80000000-%';
insert into public.venues (id, owner_id, name, city, district, status) values
  ('81000000-0000-0000-0000-000000000001', '80000000-0000-0000-0000-0000000000a1', 'Foto Saha', 'Van', 'İpekyolu', 'active');

create function pg_temp.as_owner(p_uid uuid, p_sql text) returns text language plpgsql as $$
declare r text; n bigint;
begin
  begin
    perform set_config('request.jwt.claim.sub', p_uid::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'aal', 'aal1')::text, true);
    perform set_config('role', 'authenticated', true);
    execute p_sql; get diagnostics n = row_count; r := 'ok ' || n;
  exception when others then r := 'ERR ' || sqlerrm;
  end;
  perform set_config('role', 'postgres', true);
  return r;
end $$;

do $$
declare o1 uuid := '80000000-0000-0000-0000-0000000000a1'; o2 uuid := '80000000-0000-0000-0000-0000000000a2';
        v text := '81000000-0000-0000-0000-000000000001';
        p1 text := '81000000-0000-0000-0000-000000000001/11111111-1111-1111-1111-111111111111.jpg';
        p2 text := '81000000-0000-0000-0000-000000000001/22222222-2222-2222-2222-222222222222.webp';
        r text;
begin
  -- Owner sets photos with labels.
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_paths = array[%L, %L], cover_photo_path = %L,
        photo_labels = jsonb_build_object(%L, 'exterior', %L, 'locker_room') where id = %L$q$, p1, p2, p1, p1, p2, v));
  assert r = 'ok 1', '80a owner saves labels: ' || r;
  assert (select photo_labels ->> p2 from public.venues where id = v::uuid) = 'locker_room', '80a stored';

  -- Unknown label value refused.
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, '<script>') where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b bad value: ' || r;
  -- Non-string values refused (lax-mode gap found in review M-1), including a 5 MB nested object.
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, 5) where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b number: ' || r;
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, true) where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b boolean: ' || r;
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, '[]'::jsonb) where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b empty array: ' || r;
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, jsonb_build_object('a', repeat('A', 5000000))) where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b nested blob: ' || r;
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = jsonb_build_object(%L, null) where id = %L$q$, p1, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b null: ' || r;
  -- Not an object refused.
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = '["pitch"]' where id = %L$q$, v));
  assert r like 'ERR %venues_photo_labels_ok%', '80b array: ' || r;

  -- Keys that are not photos are dropped (no free-text keys stored).
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_labels = photo_labels || '{"başka bir şey": "pitch"}' where id = %L$q$, v));
  assert r = 'ok 1', '80c extra key update: ' || r;
  assert not (select photo_labels ? 'başka bir şey' from public.venues where id = v::uuid), '80c extra key pruned';

  -- Removing a photo without touching labels (older clients) prunes its label instead of failing.
  r := pg_temp.as_owner(o1, format($q$update public.venues set photo_paths = array[%L], cover_photo_path = %L where id = %L$q$, p1, p1, v));
  assert r = 'ok 1', '80d remove photo: ' || r;
  assert (select photo_labels from public.venues where id = v::uuid) = jsonb_build_object(p1, 'exterior'), '80d pruned';

  -- Another owner cannot change it (RLS: no row matched).
  r := pg_temp.as_owner(o2, format($q$update public.venues set photo_labels = '{}' where id = %L$q$, v));
  assert r = 'ok 0', '80e other owner: ' || r;

  -- Public read.
  perform set_config('role', 'anon', true);
  assert (select photo_labels ->> p1 from public.venues where id = v::uuid) = 'exterior', '80f anon reads labels';
  perform set_config('role', 'postgres', true);
  raise notice 'ok 80 photo labels: owner writes fixed labels, junk refused or pruned, public read';
end $$;
\o
