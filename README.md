# Pages Mirror System

Lightweight but powerful CI/CD for one GitHub Pages site living at multiple URLs, always in sync.

## Rule

**One canonical repo. Every other repo is a dumb mirror. Sync is 1-way.**

Edit canonical. Mirrors update themselves. No PRs on mirrors, no 2-way merge, no conflicts, no loop triggers.

```mermaid
flowchart LR
  A[Canonical repo<br/>geek-to-me] -->|push to main| B[Sync workflow]
  B -->|force-push mirror branch| C[Mirror repo<br/>geek2me]
  B -->|force-push mirror branch| D[Mirror repo N]
  A --> E[Pages URL 1]
  C --> F[Pages URL 2]
  D --> G[Pages URL N]
```

## Why 1-way is best

- One source of truth: rollback is one revert on canonical.
- Sync is idempotent: re-running produces the same mirror.
- 2-way sync invites divergent histories, merge conflicts, and workflow loops. It only earns its cost when multiple editors refuse a canonical repo — then you need a merge queue or CRDT, which is neither lightweight nor simple.
- Mirrors need no PRs: the canonical PR (if you use PRs at all) is the only review gate.

## How it works

1. Canonical repo holds the site (`docs/` or root) and `.github/workflows/mirror.yml` (template in [`templates/mirror.yml`](templates/mirror.yml)).
2. On push to `main` (plus schedule + manual dispatch as safety nets), the workflow pushes the exact commit to each mirror repo listed in [`examples/mirrors.json`](examples/mirrors.json).
3. Each repo has GitHub Pages enabled on the same branch/path, so every URL serves identical bytes.
4. A link check runs before sync; broken links fail the canonical build, mirrors never receive them.

## Canonical URL

Pick one URL as canonical and say so in the page head, so search engines consolidate ranking instead of splitting it:

```html
<link rel="canonical" href="https://svyable.github.io/geek-to-me/">
```

Mirrors serve the same tag. That is intentional: duplicate content points home.

## Pages setup (per repo, once)

Settings → Pages → Source: **GitHub Actions** (with the included deploy workflow) or **Deploy from branch** `main` / `/docs`. Same choice everywhere. Sven flips this switch manually; the workflow cannot enable Pages for you.

## Security: least-privilege token

The default `GITHUB_TOKEN` cannot push to other repos. Use a fine-grained personal access token scoped to **only the mirror repos**, permission **Contents: Read and write**, nothing else. Store it as the `MIRROR_TOKEN` secret on the canonical repo only. Mirrors hold no secrets and run no sync workflow, so a compromised mirror cannot write back.

## Rollback

Revert the bad commit on canonical and push. Next sync force-pushes the reverted history to every mirror. All URLs roll back together, no per-mirror surgery.

## Example

[`examples/mirrors.json`](examples/mirrors.json): canonical `Svyable/geek-to-me`, mirror `Svyable/geek2me`. Add a URL by creating an empty public repo, enabling Pages, adding one line to the config, and extending the token scope.

## Files

- [`templates/mirror.yml`](templates/mirror.yml) — copy into canonical repo
- [`templates/pages.yml`](templates/pages.yml) — Pages deploy, same in every repo
- [`examples/mirrors.json`](examples/mirrors.json) — config example
- [`docs/index.html`](docs/index.html) — this explainer as a Pages site
