-- Zonez MVP schema. Run once in Supabase: SQL Editor -> paste -> Run.
-- Privacy model:
--   * Nobody can read the `availability` table directly (RLS: owner only).
--   * Other people are only ever returned by nearby_people(), which never
--     returns coordinates or distance, only the zone label.
--   * Exact location is only in `location_shares`, readable by the two friends
--     involved, and only until it expires.

create extension if not exists postgis with schema extensions;

-- ---------------------------------------------------------------- profiles
create type public.verification_status as enum ('none', 'pending', 'verified', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  first_name text not null check (char_length(first_name) between 1 and 20),
  birth_year int not null check (birth_year between 1920 and 2100), -- 18+ enforced in guard trigger
  gender text not null check (gender in ('woman', 'man', 'nonbinary')),
  interests text[] not null default '{}' check (cardinality(interests) between 3 and 5),
  bio text not null default '' check (char_length(bio) <= 200),
  job text not null default '' check (char_length(job) <= 60),
  languages text not null default '' check (char_length(languages) <= 80),
  city text not null default 'Mumbai' check (city in ('Mumbai', 'Nagpur')),
  selfie_path text,                        -- storage: selfies/<uid>/... (admins only)
  verification public.verification_status not null default 'none',
  women_only boolean not null default false,     -- only women can see me
  verified_only boolean not null default true,   -- only verified people can see me
  trusted_name text not null default '',
  trusted_phone text not null default '',
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Own row: full access. Other rows: only through the security definer
-- functions below, so we never leak trusted contact, gender etc.
create policy "own profile read" on public.profiles for select using (id = auth.uid());
create policy "own profile insert" on public.profiles for insert with check (id = auth.uid());
create policy "own profile update" on public.profiles for update using (id = auth.uid());

-- Users can't verify themselves.
create or replace function public.guard_verification() returns trigger
language plpgsql as $$
begin
  if new.birth_year > extract(year from now())::int - 18 then
    raise exception 'Zonez is for adults 18 and over';
  end if;
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.verification := 'none';
    elsif new.verification is distinct from old.verification then
      -- the only self-service move: submit a selfie for review
      if not (new.verification = 'pending' and old.verification in ('none', 'rejected')
              and new.selfie_path is not null) then
        new.verification := old.verification;
      end if;
    end if;
  end if;
  return new;
end $$;

create trigger profiles_guard_verification before insert or update on public.profiles
for each row execute function public.guard_verification();

-- ---------------------------------------------------------- private places
create table public.private_places (
  user_id uuid not null references public.profiles (id) on delete cascade,
  label text not null check (label in ('home', 'work')),
  geog extensions.geography(point) not null,
  radius_m int not null default 300 check (radius_m between 100 and 1000),
  primary key (user_id, label)
);
alter table public.private_places enable row level security;
create policy "own private places" on public.private_places for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ------------------------------------------------------------ availability
create table public.availability (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  intent text not null,
  zone_mode text not null check (zone_mode in ('radius', 'place')),
  radius_m int not null default 200 check (radius_m between 100 and 2000),
  place_id text,          -- Google place id when zone_mode = 'place'
  place_name text,
  place_type text,        -- Cafe, Pub, Mall ...
  geog extensions.geography(point) not null,   -- never returned to others
  until timestamptz not null,
  updated_at timestamptz not null default now(),
  check (zone_mode = 'radius' or place_id is not null)
);
create index availability_geog_idx on public.availability using gist (geog);
create index availability_place_idx on public.availability (place_id);
alter table public.availability enable row level security;
create policy "own availability read" on public.availability for select using (user_id = auth.uid());
-- writes only through go_available / go_invisible

-- ------------------------------------------------------ blocks and reports
create table public.blocks (
  blocker uuid not null references public.profiles (id) on delete cascade,
  blocked uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked)
);
alter table public.blocks enable row level security;
create policy "own blocks read" on public.blocks for select using (blocker = auth.uid());
create policy "own blocks delete" on public.blocks for delete using (blocker = auth.uid());

create table public.reports (
  id bigint generated always as identity primary key,
  reporter uuid references public.profiles (id) on delete set null,
  reported uuid references public.profiles (id) on delete set null,
  reason text not null,
  created_at timestamptz not null default now(),
  resolved boolean not null default false
);
alter table public.reports enable row level security; -- admins only (dashboard)

create or replace function public.is_blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from blocks where (blocker = a and blocked = b) or (blocker = b and blocked = a));
$$;

-- ---------------------------------------------------------------- requests
create table public.requests (
  id bigint generated always as identity primary key,
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  note text not null default '' check (char_length(note) <= 140),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'ignored', 'expired')),
  zone_label text not null default '',
  created_at timestamptz not null default now(),
  check (from_id <> to_id)
);
create unique index requests_one_pending on public.requests (from_id, to_id) where status = 'pending';
create index requests_to_idx on public.requests (to_id, status);
alter table public.requests enable row level security;
-- The receiver never sees "ignored" (it is silent), the sender sees it as pending until it expires.
create policy "requests read" on public.requests for select
  using (from_id = auth.uid() or (to_id = auth.uid() and status in ('pending', 'accepted')));

-- ------------------------------------------------------------- friendships
create table public.friendships (
  user_a uuid not null references public.profiles (id) on delete cascade,
  user_b uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);
alter table public.friendships enable row level security;
create policy "friendships read" on public.friendships for select
  using (auth.uid() in (user_a, user_b));

create or replace function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from friendships where user_a = least(a, b) and user_b = greatest(a, b));
$$;

-- ---------------------------------------------------------------- messages
create table public.messages (
  id bigint generated always as identity primary key,
  sender uuid not null references public.profiles (id) on delete cascade,
  recipient uuid not null references public.profiles (id) on delete cascade,
  kind text not null default 'text' check (kind in ('text', 'system')),
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index messages_pair_idx on public.messages (least(sender, recipient), greatest(sender, recipient), created_at);
alter table public.messages enable row level security;
create policy "messages read" on public.messages for select
  using (auth.uid() in (sender, recipient));
create policy "messages send to friends" on public.messages for insert
  with check (sender = auth.uid() and kind = 'text' and public.are_friends(sender, recipient));

-- --------------------------------------------------------- location shares
create table public.location_shares (
  sharer uuid not null references public.profiles (id) on delete cascade,
  viewer uuid not null references public.profiles (id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  expires_at timestamptz not null,
  updated_at timestamptz not null default now(),
  primary key (sharer, viewer)
);
alter table public.location_shares enable row level security;
create policy "shares read while live" on public.location_shares for select
  using ((sharer = auth.uid() or viewer = auth.uid()) and expires_at > now());

-- ================================================================== RPCs
-- All take/return only what the client needs. Every one is security definer
-- and checks auth.uid() itself.

create or replace function public.go_available(
  lat double precision, lng double precision, intent text, minutes int,
  zone_mode text, radius_m int default 200,
  place_id text default null, place_name text default null, place_type text default null
) returns timestamptz
language plpgsql security definer set search_path = public, extensions as $$
declare
  me uuid := auth.uid();
  pt geography := st_setsrid(st_makepoint(lng, lat), 4326)::geography;
  v_until timestamptz := now() + make_interval(mins => least(greatest(minutes, 15), 180));
begin
  if me is null then raise exception 'not signed in'; end if;
  if (select verification from profiles where id = me) <> 'verified' then
    raise exception 'verify your selfie before going available';
  end if;
  if exists (select 1 from private_places p where p.user_id = me and st_dwithin(p.geog, pt, p.radius_m)) then
    raise exception 'you are at one of your private places';
  end if;
  insert into availability as a (user_id, intent, zone_mode, radius_m, place_id, place_name, place_type, geog, until, updated_at)
  values (me, intent, zone_mode, radius_m, place_id, place_name, place_type, pt, v_until, now())
  on conflict (user_id) do update set
    intent = excluded.intent, zone_mode = excluded.zone_mode, radius_m = excluded.radius_m,
    place_id = excluded.place_id, place_name = excluded.place_name, place_type = excluded.place_type,
    geog = excluded.geog, until = excluded.until, updated_at = now();
  return v_until;
end $$;

-- Refresh position while available (called every few minutes by the app).
-- Returns false if the user has walked into a private place and was made invisible.
create or replace function public.update_position(lat double precision, lng double precision)
returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  me uuid := auth.uid();
  pt geography := st_setsrid(st_makepoint(lng, lat), 4326)::geography;
begin
  if exists (select 1 from private_places p where p.user_id = me and st_dwithin(p.geog, pt, p.radius_m)) then
    perform public.go_invisible();
    return false;
  end if;
  update availability set geog = pt, updated_at = now() where user_id = me and until > now();
  return found;
end $$;

create or replace function public.go_invisible() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from availability where user_id = auth.uid();
  -- "If they don't answer, it expires when they go invisible."
  update requests set status = 'expired' where from_id = auth.uid() and status = 'pending';
end $$;

-- Who can see whom. Two-way: the viewer must be available too.
--   radius zone: within both people's radius (or the viewer's radius if the other picked a place)
--   place zone:  the other person picked the same place
-- plus each person's own visibility settings, blocks, and expiry.
create or replace function public.can_see(viewer uuid, target uuid) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (
    select 1
    from availability me
    join availability them on them.user_id = target
    join profiles vp on vp.id = viewer
    join profiles tp on tp.id = target
    where me.user_id = viewer
      and viewer <> target
      and me.until > now() and them.until > now()
      and not public.is_blocked(viewer, target)
      and (not tp.women_only or vp.gender = 'woman')
      and (not tp.verified_only or vp.verification = 'verified')
      and (not vp.women_only or tp.gender = 'woman')
      and (not vp.verified_only or tp.verification = 'verified')
      and case me.zone_mode
            -- both zones must cover each other: a 2 km viewer can't see someone who chose 200 m from 1 km away
            when 'radius' then st_dwithin(me.geog, them.geog,
                                 case when them.zone_mode = 'radius' then least(me.radius_m, them.radius_m) else me.radius_m end)
            else them.place_id = me.place_id
          end
  );
$$;

create or replace function public.nearby_people()
returns table (
  id uuid, first_name text, age int, interests text[], intent text, zone_label text,
  verified boolean, is_friend boolean, request_status text
)
language sql stable security definer set search_path = public, extensions as $$
  select p.id, p.first_name, extract(year from now())::int - p.birth_year, p.interests, a.intent,
         case when a.zone_mode = 'place' then coalesce('at ' || a.place_name, 'here now')
              else coalesce('in your zone, at ' || lower(a.place_type), 'in your zone') end,
         p.verification = 'verified',
         public.are_friends(auth.uid(), p.id),
         (select r.status from requests r where r.from_id = auth.uid() and r.to_id = p.id
            order by r.created_at desc limit 1)
  from availability a
  join profiles p on p.id = a.user_id
  where public.can_see(auth.uid(), a.user_id)
  order by random()   -- no ordering by distance, so order leaks nothing
  limit 100;
$$;

-- People available at each place, for the "busiest places" list.
create or replace function public.place_counts(place_ids text[])
returns table (place_id text, available int)
language sql stable security definer set search_path = public as $$
  select a.place_id, count(*)::int
  from availability a
  where a.place_id = any(place_ids) and a.until > now()
    and a.user_id <> auth.uid() and not public.is_blocked(auth.uid(), a.user_id)
  group by a.place_id;
$$;

-- Public profile card, only for people you can currently see or your friends.
create or replace function public.profile_card(target uuid)
returns table (id uuid, first_name text, age int, interests text[], bio text, job text,
               languages text, verified boolean, is_friend boolean, available boolean, zone_label text)
language plpgsql stable security definer set search_path = public as $$
declare friend boolean := public.are_friends(auth.uid(), target);
begin
  if not (friend or public.can_see(auth.uid(), target)) or public.is_blocked(auth.uid(), target) then
    return;
  end if;
  return query
  select p.id, p.first_name, extract(year from now())::int - p.birth_year, p.interests,
         -- bio, job and languages unlock once you're friends
         case when friend then p.bio else '' end,
         case when friend then p.job else '' end,
         case when friend then p.languages else '' end,
         p.verification = 'verified', friend,
         exists (select 1 from availability a where a.user_id = p.id and a.until > now()),
         (select case when a.zone_mode = 'place' then 'at ' || a.place_name else 'nearby' end
            from availability a where a.user_id = p.id and a.until > now() and friend)
  from profiles p where p.id = target;
end $$;

create or replace function public.requests_left() returns int
language sql stable security definer set search_path = public as $$
  select greatest(0, 10 - count(*)::int) from requests
  where from_id = auth.uid() and created_at > now() - interval '1 hour';
$$;

create or replace function public.send_request(target uuid, note text default '')
returns bigint
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); rid bigint; label text;
begin
  if public.requests_left() <= 0 then raise exception 'You have used your 10 requests this hour'; end if;
  if not public.can_see(me, target) then raise exception 'They are no longer available'; end if;
  if public.are_friends(me, target) then raise exception 'You are already friends'; end if;
  select case when zone_mode = 'place' then 'at ' || place_name else 'in your zone' end
    into label from availability where user_id = me;
  insert into requests (from_id, to_id, note, zone_label) values (me, target, coalesce(note, ''), label)
  returning id into rid;
  return rid;
end $$;

create or replace function public.respond_request(request_id bigint, accept boolean)
returns void
language plpgsql security definer set search_path = public as $$
declare r requests;
begin
  select * into r from requests where id = request_id and to_id = auth.uid() and status = 'pending' for update;
  if not found then raise exception 'Request not found'; end if;
  if not accept then
    update requests set status = 'ignored' where id = r.id;
    return;
  end if;
  if public.is_blocked(r.from_id, r.to_id) then raise exception 'Request not found'; end if;
  update requests set status = 'accepted' where id = r.id;
  insert into friendships (user_a, user_b) values (least(r.from_id, r.to_id), greatest(r.from_id, r.to_id))
  on conflict do nothing;
  if r.note <> '' then
    insert into messages (sender, recipient, kind, body) values (r.from_id, r.to_id, 'text', r.note);
  end if;
  insert into messages (sender, recipient, kind, body) values (r.to_id, r.from_id, 'system', 'now friends');
end $$;

create or replace function public.incoming_requests()
returns table (id bigint, from_id uuid, first_name text, age int, interests text[], intent text,
               zone_label text, note text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.id, p.id, p.first_name, extract(year from now())::int - p.birth_year, p.interests,
         coalesce(a.intent, ''), r.zone_label, r.note, r.created_at
  from requests r
  join profiles p on p.id = r.from_id
  left join availability a on a.user_id = r.from_id and a.until > now()
  where r.to_id = auth.uid() and r.status = 'pending'
    and a.user_id is not null               -- sender still available, otherwise it has expired
    and not public.is_blocked(auth.uid(), r.from_id)
  order by r.created_at desc;
$$;

create or replace function public.sent_requests()
returns table (id bigint, to_id uuid, first_name text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.id, p.id, p.first_name, r.created_at
  from requests r join profiles p on p.id = r.to_id
  where r.from_id = auth.uid() and r.status in ('pending', 'ignored')  -- ignored looks pending
    and exists (select 1 from availability a where a.user_id = auth.uid() and a.until > now())
  order by r.created_at desc;
$$;

create or replace function public.my_friends()
returns table (id uuid, first_name text, interests text[], available boolean, zone_label text,
               last_message text, last_at timestamptz, since timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.first_name, p.interests,
         a.user_id is not null,
         case when a.zone_mode = 'place' then 'at ' || a.place_name when a.user_id is not null then 'available nearby' end,
         m.body, m.created_at, f.created_at
  from friendships f
  join profiles p on p.id = case when f.user_a = auth.uid() then f.user_b else f.user_a end
  left join availability a on a.user_id = p.id and a.until > now()
  left join lateral (
    select body, created_at from messages
    where (sender = auth.uid() and recipient = p.id) or (sender = p.id and recipient = auth.uid())
    order by created_at desc limit 1
  ) m on true
  where auth.uid() in (f.user_a, f.user_b)
  order by coalesce(m.created_at, f.created_at) desc;
$$;

create or replace function public.unfriend(target uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from friendships where user_a = least(auth.uid(), target) and user_b = greatest(auth.uid(), target);
  delete from location_shares where (sharer = auth.uid() and viewer = target) or (sharer = target and viewer = auth.uid());
end $$;

create or replace function public.block_user(target uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into blocks (blocker, blocked) values (auth.uid(), target) on conflict do nothing;
  perform public.unfriend(target);
  update requests set status = 'expired'
   where status = 'pending' and ((from_id = auth.uid() and to_id = target) or (from_id = target and to_id = auth.uid()));
end $$;

create or replace function public.report_user(target uuid, reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into reports (reporter, reported, reason) values (auth.uid(), target, reason);
  perform public.block_user(target);
end $$;

create or replace function public.blocked_people()
returns table (id uuid, first_name text)
language sql stable security definer set search_path = public as $$
  select p.id, p.first_name from blocks b join profiles p on p.id = b.blocked where b.blocker = auth.uid();
$$;

-- Exact location, friends only, for a limited time.
-- System message bodies with a sender read as "<sender name> <body>" ("You shared ...").
create or replace function public.share_location(friend uuid, lat double precision, lng double precision, minutes int)
returns timestamptz
language plpgsql security definer set search_path = public as $$
declare exp timestamptz := now() + make_interval(mins => least(greatest(minutes, 5), 60));
begin
  if not public.are_friends(auth.uid(), friend) then raise exception 'Only friends can see your location'; end if;
  insert into location_shares (sharer, viewer, lat, lng, expires_at, updated_at)
  values (auth.uid(), friend, lat, lng, exp, now())
  on conflict (sharer, viewer) do update set lat = excluded.lat, lng = excluded.lng,
    expires_at = excluded.expires_at, updated_at = now();
  insert into messages (sender, recipient, kind, body)
  values (auth.uid(), friend, 'system', 'shared exact location for ' || minutes || ' min');
  return exp;
end $$;

-- Moves the live pin without extending the timer.
create or replace function public.update_shared_location(lat double precision, lng double precision)
returns void
language sql security definer set search_path = public as $$
  update location_shares set lat = $1, lng = $2, updated_at = now()
  where sharer = auth.uid() and expires_at > now();
$$;

create or replace function public.stop_sharing(friend uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from location_shares where sharer = auth.uid() and viewer = friend;
  insert into messages (sender, recipient, kind, body)
  values (auth.uid(), friend, 'system', 'stopped sharing location');
end $$;

create or replace function public.ask_location(friend uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.are_friends(auth.uid(), friend) then raise exception 'Not friends'; end if;
  insert into messages (sender, recipient, kind, body)
  values (auth.uid(), friend, 'system', 'asked for exact location');
end $$;

-- Google Play requires in-app account deletion.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  delete from auth.users where id = auth.uid();
end $$;

-- Lock every function down to signed-in users.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in (
             'go_available','update_position','go_invisible','nearby_people','place_counts','profile_card',
             'requests_left','send_request','respond_request','incoming_requests','sent_requests','my_friends',
             'unfriend','block_user','report_user','blocked_people','share_location','update_shared_location',
             'stop_sharing','ask_location','delete_my_account','can_see','is_blocked','are_friends')
  loop
    execute format('revoke all on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;
-- These are internal helpers and must not be callable to probe other people.
revoke execute on function public.can_see(uuid, uuid) from authenticated;
revoke execute on function public.is_blocked(uuid, uuid) from authenticated;

-- ---------------------------------------------------------------- realtime
alter publication supabase_realtime add table public.messages, public.requests, public.location_shares, public.friendships;

-- ----------------------------------------------------------------- storage
insert into storage.buckets (id, name, public) values ('selfies', 'selfies', false) on conflict do nothing;

create policy "upload own selfie" on storage.objects for insert to authenticated
  with check (bucket_id = 'selfies' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "delete own selfie" on storage.objects for delete to authenticated
  using (bucket_id = 'selfies' and (storage.foldername(name))[1] = auth.uid()::text);
-- No select policy: only admins (dashboard / service role) can view selfies.
-- The app deletes the selfie through the storage API before delete_my_account().

-- ------------------------------------------------------------------ cleanup
-- Optional, needs the pg_cron extension (Database -> Extensions -> pg_cron).
-- select cron.schedule('zonez-cleanup', '*/10 * * * *', $$
--   delete from public.availability where until < now();
--   delete from public.location_shares where expires_at < now();
--   update public.requests set status = 'expired' where status = 'pending'
--     and not exists (select 1 from public.availability a where a.user_id = from_id and a.until > now());
-- $$);
