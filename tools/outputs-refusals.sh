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
refused "a dark figure with another shape" "with the colours swapped" sed -i '0,/<line /s//<line id="x" /' img/work-dark.svg
refused "another photo" "the photo is not the one" append img/heron.png 'x'
