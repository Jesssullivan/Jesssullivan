#!/usr/bin/env bash
# Has AnTT check that README.md is the page that specs/Lib.antt describes for segments.json, and that its links
# are the addresses of the link segments, in order. It then tests that each of those addresses is in the two data files.
# Usage: page/check.sh [SEGMENTS [PAGE [DATA [SNAPSHOT]]]], with ANTT naming the proof assistant and ANTT_LIBRARY its library.
# PAGE_SPEC names another spec to check against, which page/refusals.sh uses.
# Trusted: this script, jq, od, Bash and AnTT.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
segments=$(realpath "${1:-$root/segments.json}")
page=$(realpath "${2:-$root/README.md}")
data=$(realpath "${3:-$root/data/profile.json}")
snapshot=$(realpath "${4:-$root/data/snapshot.json}")
antt=${ANTT:?name the antt executable}
library=${ANTT_LIBRARY:?name the folder antt/lib of the Rattle source}
work=${PAGE_CHECK_WORK:-$(mktemp -d)}
[ -n "${PAGE_CHECK_WORK:-}" ] || trap 'rm -rf "$work"' EXIT

mkdir -p "$work/src" "$work/page/src"
mounts="\"native\": \"$library/native\", \"std\": \"$library\""
extensions='"native-extensions": ["nat", "char", "string"]'
echo "{ \"name\": \"Page\", \"mounts\": { \"Rattle.page\": \"page\", $mounts }, $extensions }" > "$work/antt-project.json"
echo "{ \"name\": \"Mounted_page\", \"mounts\": { \"Rattle.page\": \".\", $mounts }, $extensions }" > "$work/page/antt-project.json"
printf 'pub mod specs\npub mod types\n' > "$work/page/src/Lib.antt"
cp "${PAGE_SPEC:-$here/specs/Lib.antt}" "$work/page/src/specs.antt"
cp "$here/antt/types.antt" "$work/page/src/types.antt"
printf 'pub mod Input\npub mod Output\npub mod Reading\npub mod Verdict\n' > "$work/src/Lib.antt"
cp "$here/proofs/Reading.antt" "$here/antt/Verdict.antt" "$work/src/"

# A text's bytes, as AnTT writes a list.
bytes='def bytes: explode | map(
    if . < 128 then [.]
    elif . < 2048 then [192 + (. / 64 | floor), 128 + . % 64]
    elif . < 65536 then [224 + (. / 4096 | floor), 128 + (. / 64 | floor) % 64, 128 + . % 64]
    else [240 + (. / 262144 | floor), 128 + (. / 4096 | floor) % 64, 128 + (. / 64 | floor) % 64, 128 + . % 64]
    end) | add // [] | if length == 0 then "[]" else "[ " + (map(tostring) | join(", ")) + " ]" end;'
{
  printf 'from Rattle.page.types use Image, Link, Photo, Segment, Text\n'
  printf 'from std.List use List, [], ◌∷◌\n\nabbrev pub segments : List Segment\nsegments = [\n'
  jq -r "$bytes"'
    map(if has("text") then "  Text (\(.text | bytes))"
        elif has("link") then "  Link (\(.link.label | bytes)) (\(.link.address | bytes))"
        elif has("image") then
          "  Image (\(.image.alt | bytes)) (\(.image.light | bytes)) (\(.image.dark | bytes)) (\(.image.width | bytes))"
        elif has("photo") then "  Photo (\(.photo.path | bytes)) (\(.photo.alt | bytes)) (\(.photo.width | bytes))"
        else error("a segment of no known kind") end) | join(",\n")' "$segments"
  echo ']'
} > "$work/src/Input.antt"
printf 'from Prim.Native.Nat use ℕ\nfrom std.List use List, [], ◌∷◌\n\nabbrev pub written : List ℕ\nwritten = [ %s ]\n' \
  "$(od -An -v -tu1 "$page" | xargs | sed 's/ /, /g')" > "$work/src/Output.antt"
"$antt" check --no-cache "$work/src"

# Each link's address is one that the data gives: a row of links, a chip, a public repository of the snapshot,
# a merged pull request or a post.
jq -e --slurpfile data "$data" --slurpfile snapshot "$snapshot" '
  ($data[0] | [.links[].url] + [.chips[].url | select(. != null)]
    + ($data[0].person.login as $login | $snapshot[0]
      | [.repos[] | select(.visibility == "public") | "https://github.com/\($login)/\(.name)"]
        + [.merges[] | "https://github.com/\(.repository)/pull/\(.number)"]
        + [.posts[].url])) as $known
  | [.[] | select(has("link")) | .link.address] | all(. as $address | $known | index($address) != null)' \
  "$segments" > /dev/null || { echo "a link on the page is not in $data or $snapshot" >&2; exit 1; }
echo "page/check.sh: accepted"
