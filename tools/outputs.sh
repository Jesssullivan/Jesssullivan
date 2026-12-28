#!/usr/bin/env bash
# Tests what the program wrote. Each figure is closed XML that loads nothing and starts with its ground, and
# its dark file is its light file with the palette's colours swapped. A figure that moves has a rule for a
# reader who asks for less motion. Each name on the chart is a public repository of the snapshot. Every image on the page is a file here. No output or data file
# holds an em dash, an en dash, a phone number or a mail address other than the firm's public one. A post's title in
# the snapshot may hold a dash, since it is her feed's own text.
# Usage: tools/outputs.sh, with jq and xmllint on PATH.
set -euo pipefail
# The test for a dash reads bytes.
export LC_ALL=C
cd "$(dirname "$0")/.."
fail() { echo "tools/outputs.sh: $1" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The two inks of each role, as a sed script that turns a dark file into its light file. A placeholder keeps a
# colour that one scheme's role shares with the other scheme's from being swapped twice.
script=$(jq -r '[.roles | to_entries[] | .value | select(.light != .dark)]
  | (to_entries | map("s/\(.value.dark)/@\(.key)@/g")) + (to_entries | map("s/@\(.key)@/\(.value.light)/g")) | join(";")' \
  data/palette.json)
glow=$(jq -r '"s/stop-opacity=\"\(.glow.dark)\"/stop-opacity=\"\(.glow.light)\"/"' data/palette.json)
ground=$(jq -r .roles.ground.light data/palette.json)
count=0
for light in img/*-light.svg img/chips/*-light.svg; do
  dark=${light%-light.svg}-dark.svg
  count=$((count + 1))
  [ -f "$dark" ] || fail "$light has no dark file"
  for file in "$light" "$dark"; do
    xmllint --noout "$file" || fail "$file is not XML"
    for banned in '<script' 'href' '@import' '<image' '<foreignObject' '@font-face' '<use' '<a ' 'data:'; do
      ! grep -qF "$banned" "$file" || fail "$file holds $banned"
    done
    # A figure may point at its own gradient and its own clips, and at nothing else.
    ! grep -oE 'url\([^)]*\)' "$file" | grep -vqE '^url\(#(g|c[0-9]+)\)$' || fail "$file points outside itself"
    [ "$(grep -o 'http[^"]*' "$file" | sort -u)" = 'http://www.w3.org/2000/svg' ] || fail "$file names an address"
    # What moves has a still twin for a reader who asks for less motion.
    if grep -qE '<animate|animation:' "$file"; then
      grep -qF 'prefers-reduced-motion:reduce' "$file" || fail "$file moves and has no rule for reduced motion"
    fi
  done
  # The first shape is the ground, in the page's own colour, so the figure reads on any backdrop.
  grep -m1 -E '^<(rect|path|circle|line|text|g)' "$light" | grep -qE "^<rect x=\"0\" y=\"0\" [^>]*fill=\"$ground\"" \
    || fail "$light does not start with its ground"
  sed -e "$script" -e "$glow" "$dark" | cmp -s - "$light" || fail "$dark is not $light with the colours swapped"
  ! cmp -s "$dark" "$light" || fail "$dark and $light are the same"
done
[ "$count" = "$((6 + $(jq '.chips | length' data/profile.json)))" ] || fail "$count figures, not six and one for each chip"
[ "$(find img -name '*.svg' | wc -l)" = "$((count * 2))" ] || fail "a figure file with no pair"
echo "$count figures: closed, on their ground, and the same shapes in both schemes"

# Every repository that a figure or the page names is a public one of the snapshot.
jq -r '.repos[] | select(.visibility == "public") | .name' data/snapshot.json | sort > "$work/public"
{
  grep -oE '<text[^>]*font-size="12"[^>]*>[^<]*</text>' img/map-light.svg | sed -E 's/<[^>]*>//g' \
    | grep -vE ' |^[0-9]' || true
} | sort -u > "$work/named"
[ -s "$work/named" ] || fail "the chart names no repository"
[ -z "$(comm -23 "$work/named" "$work/public")" ] || fail "the chart names $(comm -23 "$work/named" "$work/public" | head -1), which is no public repository of the snapshot"
echo "the chart: each of its $(wc -l < "$work/named") names is a public repository of the snapshot"

# An image is written in one way, so that the last of these tests sees each one.
page=$(tr '\n' ' ' < README.md)
[[ $page != *'!['* ]] || fail "README.md holds a Markdown image"
other=$(grep -oiE '\bsrc(set)?[[:space:]]*=.?' <<< "$page" | grep -vE '^src(set)?="$' || true)
[ -z "$other" ] || fail "README.md names an image in another form: $other"
while read -r file; do
  [[ $file != *//* ]] || fail "README.md loads an image from another host"
  [ -f "$file" ] || fail "README.md shows $file, which is not here"
done < <(grep -oE '\bsrc(set)?="[^"]*"' <<< "$page" | sed -E 's/^[a-z]+="(.*)"$/\1/')
echo "$(jq -r .photo.sha256 data/profile.json)  $(jq -r .photo.path data/profile.json)" | sha256sum --check --quiet \
  || fail "the photo is not the one whose hash the data gives"
echo "the page: every image is a file of this repository, and the photo has the hash in the data"

files=(README.md segments.json img/*.svg img/chips/*.svg data/*.json)
# A post's title is her own, and the snapshot keeps it as her feed gives it. The page prints its dash as a
# character reference. So the snapshot is tried with its titles left out, and the other files whole.
jq 'del(.posts[].title)' data/snapshot.json > "$work/snapshot.json"
! grep -lP '\xe2\x80[\x93\x94]' "${files[@]/data\/snapshot.json/$work/snapshot.json}" || fail "an em dash or an en dash, in the file named above"
mail=$(grep -ohE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+' "${files[@]}" | sort -u)
[ "$mail" = 'jess@xoxd.ai' ] || fail "a mail address other than jess@xoxd.ai: $mail"
! grep -nE '(^|[^0-9])\(?[0-9]{3}\)?[-. ][0-9]{3}[-. ][0-9]{4}([^0-9]|$)' "${files[@]}" || fail "a phone number, above"
echo "no dash, no phone number and no mail address but jess@xoxd.ai"
