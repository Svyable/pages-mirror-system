# Mirrors — rollback & recovery

One source of truth means one rollback lever: **fix canonical, mirrors
follow.** No per-mirror surgery in the normal case.

## Bad deploy at every URL (normal rollback)

1. On canonical: `git revert <bad-sha>` (preferred — history stays
   honest) and push to `main`. A force-push reset also works; mirrors
   force-sync either way.
2. Canonical Pages redeploys from its deploy workflow.
3. Mirrors pick up the reverted history on their next sync
   (Mode A: within the schedule interval, or dispatch each mirror's
   sync workflow to make it immediate; Mode B: instant on push).
4. Verify: every URL in the config returns 200 and canonical/mirror
   `main` SHAs match.

## Freeze mirrors (stop the bleeding first)

If canonical is actively broken or compromised and you don't want
mirrors to replicate it yet:

- Mode A: disable the sync workflow on each mirror
  (Actions → workflow → ⋯ → Disable), or set the repo's Actions
  permissions to disabled. Mirrors keep serving their last good sync.
- Mode B: disable the mirror workflow on canonical, or revoke/rotate
  `MIRROR_TOKEN`. Mirrors freeze at their last pushed state.
- Unfreeze by re-enabling and dispatching one sync per mirror; verify
  SHAs converge.

## One mirror diverged or was tampered with

Do nothing special: the next sync force-pushes canonical history over
it. To fix immediately, dispatch that mirror's sync workflow
(Mode A) or re-run the canonical mirror workflow (Mode B).
Verify with `git ls-remote <mirror> main` vs canonical `main`.

## Mirror repo deleted / corrupted beyond sync

Recreate it from scratch — mirrors are disposable by design:

1. Create the repo again with the same name (same Pages URL).
2. `git clone --bare <canonical> && git push --mirror <mirror>`
   (or push `main` only).
3. Re-disable Issues/Wiki/Projects, re-enable Pages
   (Settings → Pages → Source: GitHub Actions).
4. Dispatch sync once; verify URL 200 + SHA match.

## Pages URL 404s but sync is green

Pages was never enabled (or was disabled) on that repo. Sync and
deploy are separate: history can be perfectly mirrored while no site
is served. Enable Settings → Pages → Source: GitHub Actions, then
dispatch the deploy/sync workflow once. See README "Pages setup".

## Sync run fails after a canonical workflow-file change

Known `GITHUB_TOKEN` limitation (see SECURITY.md): a mirror cannot
push commits that modify `.github/workflows/`. Push canonical history
to the mirror once with human credentials
(`git push --force <mirror> main` from a canonical clone), then
scheduled sync resumes. The mirror served the last good version
throughout.
