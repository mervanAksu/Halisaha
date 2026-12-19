-- Venue photo labels (2026-12-19): players see what each photo shows ("Soyunma odası", "Dış görünüm" …).
--
-- venues.photo_labels is a JSON object { "<photo path>": "<label>" }. Labels come from a fixed list so no
-- free text needs moderation; the apps translate them. A BEFORE trigger drops keys that are not in
-- photo_paths, so removing a photo (also from older clients that do not send labels) never leaves a
-- dangling label and the constraint below never blocks a removal.

alter table public.venues add column photo_labels jsonb not null default '{}'::jsonb;

create or replace function public.venues_prune_photo_labels() returns trigger
language plpgsql set search_path = public as $$
begin
  if jsonb_typeof(new.photo_labels) = 'object' then
    new.photo_labels := coalesce(
      (select jsonb_object_agg(e.key, e.value)
         from jsonb_each(new.photo_labels) e
        where e.key = any (coalesce(new.photo_paths, '{}'))),
      '{}'::jsonb);
  end if;
  return new;
end $$;
revoke all on function public.venues_prune_photo_labels() from public, anon, authenticated;
create trigger venues_prune_photo_labels
  before insert or update of photo_labels, photo_paths on public.venues
  for each row execute function public.venues_prune_photo_labels();

-- Built-in jsonb_path_exists only: no custom function in the constraint (nothing new to allow-list).
-- strict + type() check: in lax mode a number, boolean, object or [] compares as "unknown" and slips
-- through the filter (security review M-1). Values can only be the seven words below, and keys are pruned
-- to photo_paths (≤ 10 paths), so the column stays tiny.
alter table public.venues add constraint venues_photo_labels_ok check (
  jsonb_typeof(photo_labels) = 'object'
  and not jsonb_path_exists(photo_labels,
    'strict $.* ? (@.type() != "string" || !(@ == "pitch" || @ == "exterior" || @ == "locker_room" || @ == "shower" || @ == "cafe" || @ == "parking" || @ == "other"))')
);

-- Public like photo_paths; owners write it under the same RLS policy (venues_update_owner).
grant select (photo_labels) on public.venues to anon, authenticated;
grant update (photo_labels) on public.venues to authenticated;
