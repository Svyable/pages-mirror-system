# Mirrors — security model

## Trust boundary

Canonical is the only trusted writer. Mirrors are **read-only replicas
that happen to be writable by automation**: they hold no secrets, accept
no PRs, and anything pushed to them by a human is overwritten by the
next sync. A compromised mirror cannot write back to canonical — there
is no credential on a mirror that canonical accepts, and sync never
flows mirror → canonical.

## Mode A (pull-sync, zero secrets) — preferred

- Mirror workflow uses the built-in `GITHUB_TOKEN` with
  `contents: write` **on its own repo only**, plus `pages: write` /
  `id-token: write` for its own deploy. That token cannot touch
  canonical or any other mirror.
- Canonical is fetched over public HTTPS, read-only.
- Scheduled workflows only run from the default branch, and
  `workflow_dispatch` requires write access — fork PRs cannot trigger
  sync or exfiltrate anything (there is nothing to exfiltrate).
- Residual risk: if canonical `main` is compromised, mirrors faithfully
  replicate the compromise within one schedule interval. That is the
  design (one source of truth); protect canonical instead — branch
  protection / required reviews on canonical `main` protect every URL
  at once.

## Mode B (push-sync, one PAT)

The default `GITHUB_TOKEN` cannot push to other repos, so Mode B needs
exactly one credential:

- **Fine-grained PAT**, resource owner = repo owner, repository access =
  **only the mirror repos** (never canonical), permissions =
  **Contents: Read and write** and nothing else. Set an expiry and
  calendar the rotation.
- Store it as the `MIRROR_TOKEN` Actions secret **on canonical only**.
  Mirrors never see it.
- The workflow runs on `push` to `main`, `schedule`, and
  `workflow_dispatch` — never on `pull_request`, so fork PRs can't
  reach the secret. It fails closed with a clear message if the secret
  is missing.
- The token is passed via environment + git credential helper, never
  embedded in a remote URL (URLs leak into logs and error messages).
- If the PAT leaks: revoke it, issue a new one, update the one secret.
  Blast radius is "attacker can force-push mirror repos" — canonical
  and the canonical URL are untouched, and the next legitimate sync
  overwrites any tampered mirror.

## Workflow-file caveat

Pushes authenticated with `GITHUB_TOKEN` (Mode A) cannot create or
update files under `.github/workflows/`. Consequences:

- A canonical commit that changes workflow files can make a mirror's
  force-push be rejected until a human (or Mode B PAT with `workflow`
  scope) pushes that history once. The mirror keeps serving the last
  good sync meanwhile — fail-safe, not fail-open.
- Keep workflow changes rare and deliberate; after merging one, verify
  each mirror's sync run went green.

## Repo settings for mirrors

- Issues, Wiki, Projects: **disabled** (all discussion on canonical).
- Homepage: the mirror's Pages URL. Description states it is a mirror
  and names canonical.
- No branch protection on mirror `main` that blocks the sync identity;
  protection belongs on canonical, the single gate.
- Dependabot / code scanning: run on canonical only; mirrors would
  duplicate alerts for identical code.
