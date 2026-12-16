# Verified athlete profiles

Athlete email verification creates an owned, private `athlete_profiles` row immediately, without requiring the browser to return or any stats. New signups supply an athlete/parent provisioning hint; it grants no permissions. Parent signup continues to use its existing separate child-profile flow. Legacy verified athletes with no profile are recovered on their next athlete sign-in, including activation-page sign-ins.

Profile creation uses the verified Auth ID as the primary key, deterministic permanent slug, an account lock and `ON CONFLICT DO NOTHING`. Existing profiles, slugs, public data and draft payloads/versions/steps remain intact. Missing profile fields are NULL or absent JSON keys; form drafts use empty text for unfilled inputs. No default performance results are invented. Preview and checklist empty states say “Not added yet.”

Athletes may skip Basics, individual optional steps, or all remaining setup. Skip setup first confirms the latest draft save, records the skip, then opens the dashboard. Failed saves keep the editor and entered information available. “Complete my profile” resumes the saved step; checklist buttons open the corresponding step.

## Public eligibility

An individual needs a nonblank display name and sport, existing age eligibility (including teen guardian permission), and explicit sharing approval. Stats, teams, graduation year, photos and highlights remain optional. A private row is not publicly readable under the existing RLS policy; public profile/card/contact resolvers still require `is_public`. Draft edits do not modify an existing public snapshot. Parent-managed publication retains its age-group and guardian-consent requirements.

## Measurement

The internal, browser-inaccessible milestones table records first email verification (actual Auth timestamp), profile creation, onboarding skip and profile completion. Completion means first explicit publication with the minimum requirements above, not filling every optional field. Retries do not inflate counts. Existing records are not assigned invented historical creation/completion dates. Use `onboarding-metrics.sql`, setting its cohort start to the rollout time; account-level email and athlete/child profile counts have different denominators.

## Rollout

1. Apply `verified-athlete-profiles.sql` after the private-draft migration. The Supabase CLI was unavailable in this authoring environment, so this follows the repository’s existing idempotent SQL rollout convention.
2. Deploy the matching static JavaScript. Deploy the database first: the new client depends on its RPCs. Old clients can continue using private drafts during the transition.
3. Smoke-test an athlete magic link, a legacy verified account and parent sign-in on the deployed site. Inspect the funnel after rollout.

No production schema migration, customer record mutation or deployment was performed while preparing this change. Database tests use isolated synthetic PostgreSQL; browser checks use mocked Auth/data and send no emails or payments.

## Verification results

- 29 isolated PostgreSQL checks for confirmation-time creation, retry safety, legacy recovery, publication requirements, ownership, privacy, existing data and activation milestones.
- 50 existing private-draft PostgreSQL checks.
- 59 synthetic Chrome browser checks, including new signup, skip/resume, failed skip saves, returning athletes, public snapshot preservation and parent regressions.
- 30 passing Node test entries for the confirmation callback, autosave queue and purchase status; syntax, URL safety and asset checks also passed.
- Dashboard inspected at 390px and 1280px with no horizontal overflow.

Run `node work/verified-profiles.test.mjs` and `node work/drafts-database.test.mjs` with the existing sibling `pglite-runtime` fixture installed. Run the preview server (`node work/serve.mjs`) followed by `node work/run-onboarding.mjs` with Playwright and Chrome available.
