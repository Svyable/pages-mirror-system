#!/usr/bin/env bash
# Mirrors — zero-secret self-sync, run inside a MIRROR repo by
# .github/workflows/mirror-sync.yml (schedule + manual dispatch).
#
# One-way: canonical main -> this mirror's main.
# Resulting mirror history = exact canonical history + ONE bot commit that
# carries only the mirror machinery (this script, the workflow, MIRROR.md,
# and .mirror-source recording the canonical SHA). The site tree (docs/)
# is byte-identical to canonical, so every Pages URL serves the same site.
#
# Idempotent: if .mirror-source already equals canonical HEAD, exits 0
# with changed=false and pushes nothing.
#
# Env: CANONICAL_REPO (owner/repo, required), CANONICAL_BRANCH (default main),
#      GITHUB_OUTPUT (set by Actions; optional locally).
set -euo pipefail

CANONICAL_REPO="${CANONICAL_REPO:?set CANONICAL_REPO=owner/repo}"
CANONICAL_BRANCH="${CANONICAL_BRANCH:-main}"
# Files that exist only on the mirror and must survive every sync.
MIRROR_FILES=(
  ".github/workflows/mirror-sync.yml"
  ".github/mirror-sync.sh"
  "MIRROR.md"
)

emit() { # emit key=value to Actions outputs and stdout
  echo "$1"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "$1" >> "$GITHUB_OUTPUT"; fi
}

old_head="$(git rev-parse HEAD)"
git remote remove canonical 2>/dev/null || true
git remote add canonical "https://github.com/${CANONICAL_REPO}.git"
git fetch --no-tags canonical "$CANONICAL_BRANCH"
canonical_sha="$(git rev-parse FETCH_HEAD)"
echo "canonical ${CANONICAL_REPO}@${CANONICAL_BRANCH} = ${canonical_sha}"
echo "mirror HEAD before sync = ${old_head}"

recorded=""
[ -f .mirror-source ] && recorded="$(tr -d '[:space:]' < .mirror-source)"
if [ "$recorded" = "$canonical_sha" ]; then
  echo "already in sync; nothing to do"
  emit "changed=false"
  emit "canonical_sha=${canonical_sha}"
  exit 0
fi

# Preserve mirror machinery across the hard reset to canonical.
stash="$(mktemp -d)"
for f in "${MIRROR_FILES[@]}"; do
  if [ -f "$f" ]; then mkdir -p "$stash/$(dirname "$f")"; cp "$f" "$stash/$f"; fi
done

git reset --hard "$canonical_sha"
for f in "${MIRROR_FILES[@]}"; do
  if [ -f "$stash/$f" ]; then mkdir -p "$(dirname "$f")"; cp "$stash/$f" "$f"; fi
done
printf '%s\n' "$canonical_sha" > .mirror-source

# Verify the site payload before publishing anything.
test -s docs/index.html
if grep -Eq '(src|href)="/(assets/|src/)' docs/index.html; then
  echo "::error::docs/index.html uses root-absolute asset paths; mirror URL would break (use relative base './')" >&2
  exit 1
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -f "${MIRROR_FILES[@]}" .mirror-source
git commit -m "Mirror sync: ${CANONICAL_REPO}@${canonical_sha:0:12}" \
  -m "One-way sync from canonical. Do not edit this repo; edit ${CANONICAL_REPO}."
# Lease guards against clobbering a push that landed after checkout.
git push --force-with-lease="main:${old_head}" origin HEAD:refs/heads/main

emit "changed=true"
emit "canonical_sha=${canonical_sha}"
echo "mirror main now = canonical ${canonical_sha} + 1 mirror-machinery commit"
