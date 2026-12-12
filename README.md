# Mirrors

**One site, many URLs, always in sync.** Mirrors is a lightweight but
powerful CI/CD system for serving one GitHub Pages site from several
repos at once — e.g. [`Svyable/geek-to-me`](https://github.com/Svyable/geek-to-me)
(canonical, https://svyable.github.io/geek-to-me/) mirrored to
[`Svyable/geek2me`](https://github.com/Svyable/geek2me)
(https://svyable.github.io/geek2me/).

This repo is the system explainer: the rule, the workflow templates, the
config format, and the security/rollback playbooks. It is not itself a
mirror of anything.

## The rule

**One canonical repo. Every other repo is a dumb mirror. Sync is 1-way.**

Edit canonical. Mirrors update themselves. No PRs on mirrors, no 2-way
merge, no conflicts, no trigger loops.

```mermaid
flowchart LR
  A[Canonical repo<br/>geek-to-me] -->|push to main| B[Sync]
  B -->|force-push exact history| C[Mirror repo<br/>geek2me]
  B -->|force-push exact history| D[Mirror repo N]
  A --> E[Pages URL 1<br/>canonical]
  C --> F[Pages URL 2]
  D --> G[Pages URL N]
```

## Why 1-way is best

- **One source of truth.** Rollback is one revert on canonical; every URL
  follows. See [ROLLBACK.md](ROLLBACK.md).
- **Idempotent.** Re-running sync produces the same mirror. A mirror that
  drifted (bad push, manual edit) self-heals on the next run.
- **No merge machinery.** 2-way sync invites divergent histories, merge
  conflicts, and workflow loops. It only earns its cost when multiple
  editors refuse a canonical repo — then you need a merge queue or CRDT,
  which is neither lightweight nor simple.
- **Mirrors need no PRs.** The canonical PR (if you use PRs at all) is
  the only review gate. Mirror issues/PRs are disabled or ignored; any
  commit made on a mirror is overwritten by the next sync.
- **Exact history.** Mirrors carry canonical's real commit SHAs, so
  `git log`, blame, and bisect agree at every URL.

## Two sync modes

Pick per site. Both are 1-way; they differ in who pushes and how fast.

### Mode A — pull-sync, zero secrets (shipped for geek2me)

The sync workflow lives **in canonical** (so every mirror inherits it
with the exact history) and behaves by role: on canonical it validates;
on a mirror it fetches canonical `main`, force-pushes itself to match,
builds, and deploys its own Pages. The built-in `GITHUB_TOKEN` suffices
because a mirror only writes to itself and reads canonical.

- Lag: bounded by the schedule (15 min for geek2me) or manual dispatch.
- No PAT to create, rotate, or leak. Mirrors hold no secrets.
- Template: the live example is `pages-sync.yml` in
  [geek-to-me](https://github.com/Svyable/geek-to-me/tree/main/.github/workflows),
  driven by `.github/pages-sites.json` there.
- Variant for sites that must not touch canonical:
  [`templates/mirror-self-sync.yml`](templates/mirror-self-sync.yml) +
  [`templates/mirror-sync.sh`](templates/mirror-sync.sh) live only on the
  mirror (mirror = canonical history + 1 machinery commit) and deploy in
  the same job, skipping cleanly until Pages is enabled.

### Mode B — push-sync, instant (needs one PAT)

Canonical pushes to every mirror on each `main` push
([`templates/mirror.yml`](templates/mirror.yml)). Zero lag, exact HEAD,
and the PAT push triggers each mirror's own Pages deploy workflow.

- Cost: one fine-grained PAT, scoped to **only the mirror repos**,
  **Contents: Read and write**, stored as the `MIRROR_TOKEN` secret on
  canonical only. See [SECURITY.md](SECURITY.md).
- Upgrade path from Mode A: create the PAT, add the secret + workflow to
  canonical, then remove the schedule from the pull-sync workflow.

## How a mirror serves the identical site

1. The site builds to `docs/` with a **relative base** (`base: "./"` in
   Vite), so assets resolve under any repo name — `/geek-to-me/` and
   `/geek2me/` both work with zero per-mirror config. Root-absolute
   asset paths (`/assets/…`) are the one thing that breaks mirrors;
   CI rejects them.
2. Each repo deploys `docs/` via GitHub Pages (Source: **GitHub
   Actions**). geek-to-me already had `pages-deploy.yml`; mirrors reuse
   the same history, so they inherit a working deploy. Generic template:
   [`templates/pages.yml`](templates/pages.yml) — don't add it where a
   deploy workflow already exists, or Pages deploys twice.
3. Hash routing (or committed static files) means deep links refresh
   fine on Pages at every URL, no rewrites needed.
4. **Canonical link:** every copy points search engines home —
   `<link rel="canonical" href="https://svyable.github.io/geek-to-me/">`
   plus matching `og:url`, injected into the built HTML at deploy time.
   Duplicate content consolidates ranking instead of splitting it.
5. **Link check before publish:** relative `src`/`href` targets must
   exist under `docs/`, and the canonical tag must be present, or the
   build fails and mirrors never receive broken links.

## Add a URL (new mirror) in 4 steps

1. Create an empty public repo (e.g. `Svyable/<new-name>`). Disable
   Issues/Wiki/Projects; set homepage to its future Pages URL.
2. Seed it with canonical history:
   `git clone --bare <canonical> && git push --mirror <new-repo>`
   (or push just `main` if you don't want every branch mirrored).
3. Add one row to the config ([`examples/mirrors.json`](examples/mirrors.json)
   shows the shape; live config is `.github/pages-sites.json` in
   canonical). Mode B only: extend the PAT scope to the new repo.
4. Enable Pages in the new repo (below) and dispatch its sync workflow
   once. Done — it now tracks canonical forever.

## Pages setup (per repo, once, manual)

GitHub will not let a workflow enable Pages for a repo it doesn't own
the settings of, so a human flips this switch once per repo:

1. Repo → **Settings → Pages**.
2. **Build and deployment → Source: GitHub Actions.**
3. Re-run the repo's sync/deploy workflow (Actions → workflow → Run
   workflow), or wait for the next scheduled sync.
4. Verify `https://<owner>.github.io/<repo>/` returns 200 and matches
   canonical.

Until then the site URL 404s and deploy steps fail or skip — that is
expected, not a sync failure. Check sync health by comparing SHAs:
canonical `main` vs mirror `main` should match (Mode A: within one
schedule interval).

## Config

[`examples/mirrors.json`](examples/mirrors.json) — canonical repo/branch,
Pages path, mirror list with URLs, `mirror_prs: false`, sync direction.
One row per URL is the whole scaling story.

## Files

- [`templates/mirror.yml`](templates/mirror.yml) — Mode B push-sync, copy into canonical
- [`templates/mirror-self-sync.yml`](templates/mirror-self-sync.yml) + [`templates/mirror-sync.sh`](templates/mirror-sync.sh) + [`templates/MIRROR.md`](templates/MIRROR.md) — Mode A variant, copy into a mirror only
- [`templates/pages.yml`](templates/pages.yml) — generic Pages deploy (skip if one exists)
- [`examples/mirrors.json`](examples/mirrors.json) — config example (geek-to-me → geek2me)
- [`scripts/check-links.mjs`](scripts/check-links.mjs) — local + live link check
- [`SECURITY.md`](SECURITY.md) — token scoping, threat model, what mirrors can/can't do
- [`ROLLBACK.md`](ROLLBACK.md) — revert, freeze, and per-mirror recovery
- [`docs/index.html`](docs/index.html) — this explainer as a Pages site

## Live instance

| Role | Repo | URL |
|---|---|---|
| Canonical | [Svyable/geek-to-me](https://github.com/Svyable/geek-to-me) | https://svyable.github.io/geek-to-me/ |
| Mirror | [Svyable/geek2me](https://github.com/Svyable/geek2me) | https://svyable.github.io/geek2me/ |
| System | [Svyable/pages-mirror-system](https://github.com/Svyable/pages-mirror-system) | https://svyable.github.io/pages-mirror-system/ |
