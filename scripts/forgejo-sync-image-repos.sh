#!/usr/bin/env bash
# Sync HA add-on tree(s) from this monorepo into Forgejo image SoT repos.
#
# Must run on a host that can resolve/reach git.stadthagen.dev (LAN).
# GitHub-hosted Actions cannot (DNS → 192.168.0.215). Prefer Forgejo workflow
# sync-from-mosquitto-custom.yml for automation; this script is the LAN/manual path
# (also used for chicken-egg first push so Actions exist on Forgejo).
#
# Local (keychain / HTTPS credential):
#   ./scripts/forgejo-sync-image-repos.sh
#   ./scripts/forgejo-sync-image-repos.sh mosquitto-ldap
#
# Env:
#   FORGEJO_GIT          default https://git.stadthagen.dev
#   FORGEJO_PUSH_USER    HTTPS username (often your Forgejo user; CI may use oauth2)
#   FORGEJO_PUSH_TOKEN   HTTPS password / PAT (write to target repos)
#   WORKDIR              clone cache (default /tmp/forgejo-image-repo-sync)
#   DRY_RUN=1            prepare commits but do not push
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKDIR="${WORKDIR:-/tmp/forgejo-image-repo-sync}"
FORGEJO_GIT="${FORGEJO_GIT:-https://git.stadthagen.dev}"
DRY_RUN="${DRY_RUN:-0}"
ONLY="${1:-all}"

# name|src_rel|forgejo_org/repo
declare -a MAP=(
  "mosquitto-ldap|mosquitto_ldap|dev/mosquitto-ldap"
)

clone_url() {
  local repo="$1"
  if [[ -n "${FORGEJO_PUSH_TOKEN:-}" ]]; then
    local user="${FORGEJO_PUSH_USER:-oauth2}"
    # URL-encode is unnecessary for typical PATs; avoid printing token.
    printf 'https://%s:%s@git.stadthagen.dev/%s.git' "$user" "$FORGEJO_PUSH_TOKEN" "$repo"
  else
    printf '%s/%s.git' "$FORGEJO_GIT" "$repo"
  fi
}

sync_tree() {
  local src="$1"
  local dest="$2"

  [[ -d "$src" ]] || { echo "missing source $src" >&2; return 1; }
  [[ -f "$src/Dockerfile" && -f "$src/config.yaml" && -f "$src/build.yaml" ]] || {
    echo "missing Dockerfile/config.yaml/build.yaml under $src" >&2
    return 1
  }

  for f in Dockerfile config.yaml build.yaml README.md DOCS.md CHANGELOG.md \
           icon.png logo.png .dockerignore .gitignore; do
    if [[ -e "$src/$f" ]]; then
      cp "$src/$f" "$dest/$f"
    fi
  done

  if [[ -d "$src/rootfs" ]]; then
    mkdir -p "$dest/rootfs"
    rsync -a --delete "$src/rootfs/" "$dest/rootfs/"
  fi

  if [[ -d "$src/translations" ]]; then
    mkdir -p "$dest/translations"
    rsync -a --delete "$src/translations/" "$dest/translations/"
  fi

  if [[ -d "$src/.forgejo" ]]; then
    mkdir -p "$dest/.forgejo"
    rsync -a --delete "$src/.forgejo/" "$dest/.forgejo/"
  fi
}

mkdir -p "$WORKDIR"

for entry in "${MAP[@]}"; do
  IFS='|' read -r name src_rel repo <<<"${entry}"
  if [[ "$ONLY" != "all" && "$ONLY" != "$name" ]]; then
    continue
  fi

  src="${ROOT}/${src_rel}"
  dest="${WORKDIR}/${repo//\//_}"
  echo "==> sync ${name} (${src_rel} → ${repo})"

  if [[ -d "$dest/.git" ]]; then
    git -C "$dest" remote set-url origin "$(clone_url "$repo")"
    git -C "$dest" fetch origin
    git -C "$dest" checkout main 2>/dev/null || git -C "$dest" checkout -b main
    git -C "$dest" pull --ff-only origin main 2>/dev/null || true
  else
    rm -rf "$dest"
    if git ls-remote --heads "$(clone_url "$repo")" main 2>/dev/null | grep -q .; then
      git clone --depth 20 "$(clone_url "$repo")" "$dest"
    else
      # Empty repo (terraform auto_init=false): first content push.
      mkdir -p "$dest"
      git -C "$dest" init -b main
      git -C "$dest" remote add origin "$(clone_url "$repo")"
    fi
  fi

  # Avoid leaking token in later `git remote -v` / status tooling.
  git -C "$dest" remote set-url origin "${FORGEJO_GIT}/${repo}.git"

  sync_tree "$src" "$dest"

  git -C "$dest" add -A
  if git -C "$dest" diff --cached --quiet; then
    echo "unchanged ${repo}"
    continue
  fi

  local_sha="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"
  ver="$(grep -E '^version:' "${src}/config.yaml" | head -1 | sed -E 's/^version:[[:space:]]*"?([^"]*)"?.*/\1/' | tr -d '[:space:]')"
  msg="sync: ${name} ${ver} from mosquitto-custom@${local_sha}"

  git -C "$dest" \
    -c user.name='mosquitto-custom-forgejo-sync' \
    -c user.email='forgejo-sync@stadthagen.dev' \
    -c commit.gpgsign=false \
    commit -m "$msg"

  if [[ "$DRY_RUN" == "1" ]]; then
    echo "DRY_RUN: not pushing ${repo} ($(git -C "$dest" rev-parse --short HEAD))"
    continue
  fi

  # Re-apply auth only for push.
  git -C "$dest" remote set-url origin "$(clone_url "$repo")"
  git -C "$dest" push -u origin HEAD:main
  git -C "$dest" remote set-url origin "${FORGEJO_GIT}/${repo}.git"
  echo "pushed ${repo} ($(git -C "$dest" rev-parse --short HEAD))"
done

echo "Done."
