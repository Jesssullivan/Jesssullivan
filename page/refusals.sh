#!/usr/bin/env bash
# Shows that page/check.sh refuses what it should: a page with a link that no segment gives, a spec that writes
# a link of its own, and a link whose address the data lacks. It first needs the true page to be accepted.
# Usage: page/refusals.sh, with ANTT and ANTT_LIBRARY set as for page/check.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# AnTT returns 1 for what it refuses, and another status for a limit or a fault of its own.
refused() {
  local what=$1 status=0
  shift
  "$@" > "$work/log" 2>&1 || status=$?
  if [ "$status" != 1 ]; then
    cat "$work/log" >&2
    echo "page/refusals.sh: exit $status, not 1: $what" >&2
    exit 1
  fi
  echo "refused, as it should be: $what"
}

"$here/check.sh" > "$work/log" 2>&1 || { cat "$work/log" >&2; echo "page/refusals.sh: the true page is refused" >&2; exit 1; }
echo "accepted: the page as built"

{ cat "$root/README.md"; echo '[more](https://example.com/)'; } > "$work/added.md"
refused "a page with one added link" "$here/check.sh" "$root/segments.json" "$work/added.md"

sed 's/^emit (Text text) = text$/emit (Text text) = text ++ [ 91, 120, 93, 40, 121, 41 ]/' "$here/specs/Lib.antt" > "$work/Lib.antt"
if cmp -s "$here/specs/Lib.antt" "$work/Lib.antt"; then
  echo "page/refusals.sh: the spec has no line to break" >&2
  exit 1
fi
refused "a spec that writes a link of its own" env PAGE_SPEC="$work/Lib.antt" "$here/check.sh"

jq '.links |= map(select(.id != "rattle"))' "$root/data/profile.json" > "$work/profile.json"
refused "a link whose address the data lacks" "$here/check.sh" "$root/segments.json" "$root/README.md" "$work/profile.json"

jq '.repos |= map(select(.name != "tummycrypt"))' "$root/data/snapshot.json" > "$work/snapshot.json"
refused "a link to a repository that the snapshot lacks" "$here/check.sh" "$root/segments.json" "$root/README.md" \
  "$root/data/profile.json" "$work/snapshot.json"
