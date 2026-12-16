-- Apply after private_profile_drafts. Existing rows are never rewritten.
-- CLI unavailable in authoring environment; idempotent SQL follows existing repo convention.
begin;
alter table public.athlete_profiles alter column display_name drop not null;
create or replace function public.validate_scoutcard_profile()
returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='UPDATE' and new.slug is distinct from old.slug then
   raise exception 'Your permanent profile address cannot be changed.';
 end if;
 if (new.is_public and (coalesce(char_length(trim(new.display_name)),0) not between 1 and 60
       or coalesce(char_length(trim(new.sport)),0) not between 1 and 40))
   or char_length(coalesce(new.display_name,''))>60
   or char_length(coalesce(new.sport,''))>40
   or (coalesce(new.graduation_year,'')<>'' and new.graduation_year !~ '^20[0-9]{2}$')
   or char_length(coalesce(new.position,''))>80 or char_length(coalesce(new.accolade,''))>200
   or char_length(coalesce(new.highlight_url,''))>1000
   or (coalesce(new.highlight_url,'')<>'' and new.highlight_url !~ '^https?://')
   or jsonb_typeof(new.details) <> 'object' or octet_length(new.details::text)>40000
 then raise exception 'Please check your profile name, sport, year, and field lengths.'; end if;
 if exists (
   select 1 from jsonb_each(new.details) d
   where (d.key <> 'sport_metrics' and (d.key not in ('team','club_team','stats','academics','events','bio') or jsonb_typeof(d.value)<>'string'))
      or (d.key = 'sport_metrics' and jsonb_typeof(d.value)<>'object')
 )
 then raise exception 'Profile details contain an unsupported field.'; end if;
 if new.details ? 'sport_metrics' then
   if (select count(*) from jsonb_each(new.details->'sport_metrics')) > 12
      or exists (
        select 1 from jsonb_each(new.details->'sport_metrics') metric
        where metric.key !~ '^[a-z][a-z0-9_]{0,39}$'
           or jsonb_typeof(metric.value)<>'string'
           or char_length(metric.value #>> '{}') > 120
      )
   then raise exception 'Sport results must be short text values.'; end if;
 end if;
 if char_length(coalesce(new.details->>'club_team',''))>120
   or char_length(coalesce(new.details->>'team',''))>120
   or char_length(coalesce(new.details->>'stats',''))>2000
   or char_length(coalesce(new.details->>'academics',''))>1000
   or char_length(coalesce(new.details->>'events',''))>2000
   or char_length(coalesce(new.details->>'bio',''))>1500
 then raise exception 'Please shorten the profile details to the allowed lengths.'; end if;
 new.updated_at=now();
 return new;
end; $$;

-- Draft forms use blank text for unset text fields; the persistent profile
-- keeps NULL. Keep the existing save/validation/versioning implementation.
do $$ declare source text:=pg_get_functiondef('scoutcard_internal.save_scoutcard_draft(uuid,boolean,jsonb,integer,integer,uuid,jsonb)'::regprocedure);
begin
 execute replace(source, 'jsonb_build_object(''display_name'',p.display_name,', 'jsonb_build_object(''display_name'',coalesce(p.display_name,''''),');
end;$$;

alter table scoutcard_internal.onboarding_milestones drop constraint if exists onboarding_milestones_event_check;
alter table scoutcard_internal.onboarding_milestones add constraint onboarding_milestones_event_check
 check(event in ('draft_created','profile_published','email_verified','profile_created','onboarding_skipped','profile_completed'));

-- Internal helper is not callable by browser roles. It never overwrites a
-- profile, draft, public flag, slug or existing milestone on retry.
create or replace function scoutcard_internal.ensure_athlete_profile(account_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare confirmed_at timestamptz;
begin
 select email_confirmed_at into confirmed_at from auth.users where id=account_id;
 if confirmed_at is null then raise exception 'Confirm your email before creating an athlete profile.';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(account_id::text,472));
 insert into scoutcard_internal.onboarding_milestones(profile_id,owner_id,event,occurred_at)
 values(account_id,account_id,'email_verified',confirmed_at) on conflict do nothing;
 insert into public.athlete_profiles(id,owner_id,parent_managed,slug,display_name,is_public)
 values(account_id,account_id,false,'athlete-'||replace(account_id::text,'-',''),null,false)
 on conflict(id) do nothing;
 -- Recover pre-existing drafts without changing their version, payload or step.
 -- Their old null base otherwise looks like a conflicting profile on publish.
 update public.athlete_profile_drafts d set base_profile_updated_at=p.updated_at
 from public.athlete_profiles p where d.profile_id=account_id and p.id=d.profile_id
 and d.owner_id=account_id and not d.parent_managed and d.base_profile_updated_at is null
 and not p.is_public;
end;$$;
revoke all on function scoutcard_internal.ensure_athlete_profile(uuid) from public,anon,authenticated;

create or replace function scoutcard_internal.ensure_current_athlete_profile()
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Sign in before creating an athlete profile.';end if;
 perform scoutcard_internal.ensure_athlete_profile(auth.uid());
end;$$;
revoke all on function scoutcard_internal.ensure_current_athlete_profile() from public,anon;
grant execute on function scoutcard_internal.ensure_current_athlete_profile() to authenticated;
create or replace function public.ensure_scoutcard_athlete_profile()
returns void language sql security invoker set search_path='' as $$select scoutcard_internal.ensure_current_athlete_profile();$$;
revoke all on function public.ensure_scoutcard_athlete_profile() from public,anon;
grant execute on function public.ensure_scoutcard_athlete_profile() to authenticated;

-- Metadata chooses a signup path only; verified email + server-derived ID are
-- required regardless of its value. Parent emails never imply a child profile.
create or replace function scoutcard_internal.provision_verified_athlete()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.email_confirmed_at is not null and new.raw_user_meta_data->>'scoutcard_signup_kind'='athlete' then
  perform scoutcard_internal.ensure_athlete_profile(new.id);
 end if;
 return new;
end;$$;
revoke all on function scoutcard_internal.provision_verified_athlete() from public,anon,authenticated;
drop trigger if exists scoutcard_verified_athlete on auth.users;
create trigger scoutcard_verified_athlete after insert or update of email_confirmed_at on auth.users
 for each row execute function scoutcard_internal.provision_verified_athlete();

create or replace function scoutcard_internal.athlete_activation_events()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
  insert into scoutcard_internal.onboarding_milestones(profile_id,owner_id,event)
  values(new.id,new.owner_id,'profile_created') on conflict do nothing;
 end if;
 if new.is_public and (tg_op='INSERT' or not old.is_public) then
  insert into scoutcard_internal.onboarding_milestones(profile_id,owner_id,event)
  values(new.id,new.owner_id,'profile_completed') on conflict do nothing;
 end if;
 return new;
end;$$;
revoke all on function scoutcard_internal.athlete_activation_events() from public,anon,authenticated;
drop trigger if exists scoutcard_activation_events on public.athlete_profiles;
create trigger scoutcard_activation_events after insert or update on public.athlete_profiles
 for each row execute function scoutcard_internal.athlete_activation_events();

create or replace function scoutcard_internal.skip_onboarding(athlete_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not exists(select 1 from public.athlete_profile_drafts
  where profile_id=athlete_id and owner_id=auth.uid()) then raise exception 'Load your own draft before skipping setup.';end if;
 insert into scoutcard_internal.onboarding_milestones(profile_id,owner_id,event)
 values(athlete_id,auth.uid(),'onboarding_skipped') on conflict do nothing;
end;$$;
revoke all on function scoutcard_internal.skip_onboarding(uuid) from public,anon;
grant execute on function scoutcard_internal.skip_onboarding(uuid) to authenticated;
create or replace function public.skip_scoutcard_onboarding(athlete_id uuid)
returns void language sql security invoker set search_path='' as $$select scoutcard_internal.skip_onboarding(athlete_id);$$;
revoke all on function public.skip_scoutcard_onboarding(uuid) from public,anon;
grant execute on function public.skip_scoutcard_onboarding(uuid) to authenticated;
notify pgrst,'reload schema';
commit;
