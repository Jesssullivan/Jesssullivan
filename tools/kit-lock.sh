#!/usr/bin/env bash
# The kit's lock: the sha256 of each file of kit/src, in kit.lock.json. A repository that takes a copy of the
# kit keeps this file beside it, and so can show that its copy is this one.
# Usage: tools/kit-lock.sh to test the lock against the files, tools/kit-lock.sh --write to write it.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
lock=$(cd kit/src && sha256sum -- *.rt | jq -R -s '{
  schema: 1,
  kit: "kit/src",
  home: "https://github.com/Jesssullivan/Jesssullivan",
  files: (split("\n") | map(select(length > 0) | split("  ") | { path: .[1], sha256: .[0] }))
}')
if [ "${1:-}" = --write ]; then
  echo "$lock" > kit.lock.json
  echo "tools/kit-lock.sh: wrote kit.lock.json"
elif [ "$lock" = "$(cat kit.lock.json)" ]; then
  echo "tools/kit-lock.sh: the lock holds for $(jq '.files | length' kit.lock.json) files"
else
  echo "tools/kit-lock.sh: kit.lock.json is not the lock of kit/src. Run just kit-lock" >&2
  exit 1
fi
