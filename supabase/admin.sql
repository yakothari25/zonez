-- Handy queries for running the beta from the Supabase SQL Editor.

-- 1. Selfies waiting for review (open each path in Storage -> selfies).
select id, first_name, gender, birth_year, city, selfie_path, created_at
from public.profiles where verification = 'pending' order by created_at;

-- 2. Approve or reject one person.
-- update public.profiles set verification = 'verified' where id = '<uuid>';
-- update public.profiles set verification = 'rejected' where id = '<uuid>';

-- 3. Open reports.
select r.id, r.created_at, r.reason, rp.first_name as reporter, rd.first_name as reported, r.reported as reported_id
from public.reports r
left join public.profiles rp on rp.id = r.reporter
left join public.profiles rd on rd.id = r.reported
where not r.resolved order by r.created_at desc;

-- 4. Ban someone: remove verification so they can't go available, and hide them now.
-- update public.profiles set verification = 'rejected' where id = '<uuid>';
-- delete from public.availability where user_id = '<uuid>';

-- 5. Beta health.
select
  (select count(*) from public.profiles) as users,
  (select count(*) from public.profiles where verification = 'verified') as verified,
  (select count(*) from public.availability where until > now()) as available_now,
  (select count(*) from public.friendships) as friendships,
  (select count(*) from public.messages where created_at > now() - interval '1 day') as messages_24h;
