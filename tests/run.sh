#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
while IFS= read -r -d '' file; do bash -n "$file"; done < <(find "$ROOT" -name '*.sh' -not -path '*/dist/*' -print0)
for file in "$ROOT"/tests/test_*.py; do python3 "$file"; done

if (( EUID == 0 )); then bash "$ROOT/tests/test_mode_fixes.sh"; fi
