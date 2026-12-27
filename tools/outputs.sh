#!/usr/bin/env bash
# Tests what the program wrote. Each figure is closed XML that loads nothing, and its dark file is its light
# file with the palette's colours swapped. The page loads no image from another host. No output or data file
# holds an em dash, an en dash, a phone number or a mail address other than the firm's public one.
# Usage: tools/outputs.sh, with jq and xmllint on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "tools/outputs.sh: $1" >&2; exit 1; }

for name in work upstream learning; do
  light=img/$name-light.svg dark=img/$name-dark.svg
  for file in $light $dark; do
    xmllint --noout "$file" || fail "$file is not XML"
    for banned in '<script' 'href' 'url(' '@import' '<image' '<foreignObject' '@font-face'; do
      ! grep -qF "$banned" "$file" || fail "$file holds $banned"
    done
    ! grep -qE '<(rect|path)[^>]*width="1200"' "$file" || fail "$file paints a ground"
    [ "$(grep -o 'http[^"]*' "$file" | sort -u)" = 'http://www.w3.org/2000/svg' ] || fail "$file names an address"
  done
  script=$(jq -r '[.name, .mark, .ink] | map("s/\(.dark)/\(.light)/g") | join(";")' data/palette.json)
  sed "$script" "$dark" | cmp -s - "$light" || fail "$dark is not $light with the colours swapped"
  ! cmp -s "$dark" "$light" || fail "$dark and $light are the same"
done
echo "three figures: closed, with no ground, and the same shapes in both schemes"

! grep -oE '(src|srcset)="[^"]*"' README.md | grep -q 'http' || fail "README.md loads an image from another host"
grep -oE '(src|srcset)="[^"]*"' README.md | sed -E 's/^[a-z]+="(.*)"$/\1/' | while read -r file; do
  [ -f "$file" ] || fail "README.md shows $file, which is not here"
done
echo "$(jq -r .photo.sha256 data/profile.json)  $(jq -r .photo.path data/profile.json)" | sha256sum --check --quiet \
  || fail "the photo is not the one whose hash the data gives"
echo "the page: every image is a file of this repository, and the photo has the hash in the data"

files=(README.md segments.json img/*.svg data/*.json)
! grep -lP '\xe2\x80[\x93\x94]' "${files[@]}" || fail "an em dash or an en dash, in the file named above"
mail=$(grep -ohE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+' "${files[@]}" | sort -u)
[ "$mail" = 'jess@xoxd.ai' ] || fail "a mail address other than jess@xoxd.ai: $mail"
! grep -nE '(^|[^0-9])\(?[0-9]{3}\)?[-. ][0-9]{3}[-. ][0-9]{4}([^0-9]|$)' "${files[@]}" || fail "a phone number, above"
echo "no dash, no phone number and no mail address but jess@xoxd.ai"
