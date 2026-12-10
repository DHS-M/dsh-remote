#!/usr/bin/env bash
set -euo pipefail

ROOT=${DSH_REMOTE_DIR:-"$HOME/dsh-remote-build"}
REF=${DSH_REMOTE_REF:-main}
UPSTREAM=${DSH_REMOTE_UPSTREAM:-https://github.com/deepseek-ai/deepseek-harness.git}
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

if [[ -e "$ROOT/.git" ]]; then
  git -C "$ROOT" fetch --depth=1 origin "$REF"
  git -C "$ROOT" checkout --detach FETCH_HEAD
else
  mkdir -p "$(dirname "$ROOT")"
  git clone --depth=1 --branch "$REF" "$UPSTREAM" "$ROOT"
fi

"$HERE/scripts/apply-remote-patch.sh" "$ROOT"
cd "$ROOT"

if ! command -v pnpm >/dev/null 2>&1; then
  corepack enable
  corepack prepare pnpm@10.4.1 --activate
fi

pnpm install
if pnpm run | grep -qE '^  build'; then
  pnpm run build
elif pnpm --filter @deepseek-ai/dsh run build; then
  :
else
  echo "No upstream build script was found. Dependencies are installed; see the upstream README for the build command." >&2
fi

echo
printf 'dsh-remote checkout ready at %s\n' "$ROOT"
printf 'Start the web UI with:\n  cd %q && node --import tsx/esm apps/cli/src/bin.ts web --host 0.0.0.0 --open-authority --no-open\n' "$ROOT"
