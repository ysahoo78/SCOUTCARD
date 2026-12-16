-- Operator-only activation funnel. Set cohort_start to the actual rollout time.
-- Milestones count first occurrences, not callback attempts or form contents.
with settings as (select '2026-12-16T00:00:00Z'::timestamptz as cohort_start),
cohort as (select id from auth.users,settings where created_at >= cohort_start),
events as (
 select event,profile_id,owner_id from scoutcard_internal.onboarding_milestones
 where owner_id in(select id from cohort)
)
select
 (select count(*) from cohort) as accounts_created,
 (select count(*) from events where event='email_verified') as emails_verified,
 (select count(*) from events where event='profile_created') as profiles_created,
 (select count(*) from events where event='onboarding_skipped') as onboarding_skipped,
 (select count(*) from events where event='profile_completed') as profiles_completed,
 (select count(*) from events where event='draft_created') as profiles_started,
 (select count(*) from events where event='profile_published') as profiles_first_published;
