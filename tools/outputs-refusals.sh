#!/usr/bin/env bash
# Shows that tools/outputs.sh refuses what it should. Each test changes one thing in a copy of this folder.
# Usage: tools/outputs-refusals.sh, with jq and xmllint on PATH.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# refused WHAT WHY COMMAND...: COMMAND runs in a copy, and tools/outputs.sh then has to fail for the reason WHY.
refused() {
  local what=$1 why=$2 copy
  shift 2
  copy=$(mktemp -d -p "$work")
  cp -r "$here"/{README.md,segments.json,data,img,tools} "$copy"
  (cd "$copy" && "$@")
  if "$copy/tools/outputs.sh" > "$work/log" 2>&1; then
    echo "tools/outputs-refusals.sh: accepted, and should not be: $what" >&2
    exit 1
  fi
  grep -qF "$why" "$work/log" || { cat "$work/log" >&2; echo "tools/outputs-refusals.sh: another reason: $what" >&2; exit 1; }
  echo "refused, as it should be: $what"
}

append() { printf '%b\n' "$2" >> "$1"; }

refused "a second mail address" "a mail address other than" append README.md 'someone@example.com'
refused "a phone number" "a phone number" append README.md '555-555-0100'
refused "an em dash" "an em dash or an en dash" append README.md 'one \xe2\x80\x94 two'
refused "an image from another host" "loads an image from another host" append README.md '<img src="https://example.com/x.svg">'
refused "a Markdown image" "holds a Markdown image" append README.md '![xoxd.ai](https://xoxd.ai/)'
refused "an image in single quotes" "in another form" append README.md "<img src='https://example.com/x.svg'>"
refused "an image with no quotes" "in another form" append README.md '<img SRC=https://example.com/x.svg>'
refused "an image with a space before its address" "in another form" append README.md '<img src ="https://example.com/x.svg">'
refused "an image that is not here" "which is not here" append README.md '<img src="img/none.svg">'
refused "a figure that is not XML" "is not XML" append img/work-light.svg '<svg>'
refused "a figure with a script" "holds <script" sed -i 's|</svg>|<script/></svg>|' img/work-light.svg
refused "a figure that loads a font" "holds @font-face" sed -i 's|</svg>|<style>@font-face{}</style></svg>|' img/map-dark.svg
refused "a figure that points at a file" "points outside itself" sed -i '0,/fill="[^"]*"/s//fill="url(x.svg#g)"/' img/year-light.svg
refused "a chip with a link" "holds href" sed -i 's|<circle |<circle href="x" |' img/chips/blog-light.svg
refused "a dark figure with another shape" "with the colours swapped" sed -i '0,/<line /s//<line id="x" /' img/work-dark.svg
refused "a dark chip with another label" "with the colours swapped" sed -i 's|>Blog<|>Blag<|' img/chips/blog-dark.svg
refused "a figure with no ground" "does not start with its ground" sed -i '0,/<rect [^>]*>/s///' img/upstream-light.svg
refused "a figure with one scheme" "has no dark file" rm img/learning-dark.svg
refused "a figure that moves for every reader" "no rule for reduced motion" sed -i 's|@media (prefers-reduced-motion:reduce){[^<]*</style>|</style>|' img/hello-light.svg
refused "a chart that names a repository the snapshot lacks" "is no public repository" sed -i 's|>quickchpl<|>quietchpl<|' img/map-light.svg img/map-dark.svg
refused "another photo" "the photo is not the one" append img/heron.png 'x'
refused "an em dash in the words of the data" "an em dash or an en dash" sed -i 's|Nice to meet you|Nice \xe2\x80\x94 to meet you|' data/profile.json
refused "an en dash in a repository's name" "an em dash or an en dash" sed -i '0,/"name": "/s//"name": "\xe2\x80\x93/' data/snapshot.json

# A post's title is her feed's own text, so a dash in it in the snapshot is no fault.
copy=$(mktemp -d -p "$work")
cp -r "$here"/{README.md,segments.json,data,img,tools} "$copy"
sed -i '0,/"title": "/s//"title": "\xe2\x80\x94 /' "$copy/data/snapshot.json"
"$copy/tools/outputs.sh" > "$work/log" 2>&1 || { cat "$work/log" >&2; echo "tools/outputs-refusals.sh: refused, and should not be: a dash in a post's title" >&2; exit 1; }
echo "accepted, as it should be: a dash in a post's title in the snapshot"
