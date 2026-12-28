#!/usr/bin/env bash
# Runs the program on data that breaks one rule at a time. Each run must give that rule's exit status and
# write no file. A last run on the true data must write the committed page and figures, byte for byte.
# Usage: tools/refusals.sh PROGRAM
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
program=$(realpath "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
count=0
# One sentence that is given word for word.
greeting='(.sentences[] | select(.id == "t3"))'

# expect STATUS WHAT FILTER: the profile data through that jq filter.
expect() {
  local status=$1 what=$2 filter=$3 folder
  count=$((count + 1))
  folder=$work/$count
  mkdir -p "$folder/data" "$folder/img"
  cp "$here/data/palette.json" "$folder/data/"
  jq "$filter" "$here/data/profile.json" > "$folder/data/profile.json"
  run "$status" "$what" "$folder"
}

run() {
  local status=$1 what=$2 folder=$3 got=0
  (cd "$folder" && "$program") || got=$?
  [ "$got" = "$status" ] || { echo "tools/refusals.sh: exit $got, not $status: $what" >&2; exit 1; }
  if [ "$status" != 0 ] && [ -n "$(find "$folder" -type f ! -path '*/data/*')" ]; then
    echo "tools/refusals.sh: a file was written: $what" >&2
    exit 1
  fi
  echo "exit $status, as it should be: $what"
}

mkdir -p "$work/none/img"
run 1 "no data file" "$work/none"
mkdir -p "$work/cut/data" "$work/cut/img"
cp "$here/data/palette.json" "$work/cut/data/"
head -c 300 "$here/data/profile.json" > "$work/cut/data/profile.json"
run 2 "JSON that stops early" "$work/cut"
expect 3 "no as_of" 'del(.as_of)'
expect 3 "a width that is text" '.photo.width = "672"'
expect 3 "a sentence with no place in the layout" '.sentences += [.sentences[0] | .id = "t9"]'
expect 3 "a sentence that the layout names and the data lacks" '.sentences |= map(select(.id != "w6"))'
expect 4 "a label with a closing bracket" '.links[0].label = "a]b"'
expect 4 "an address with a space" '.links[0].url = "https://xoxd.ai/a b"'
expect 4 "a sentence with a closing bracket" "$greeting"'.text = "Nice ] to meet you"'
expect 5 "a sentence that names a link the data lacks" "$greeting"'.text = "See {nowhere}."'
expect 6 "a sentence with an em dash" "$greeting"'.text = "Nice \u2014 to meet you"'
expect 6 "a role with an en dash" '.roles[0].role = "First \u2013 fellow"'
expect 7 "a short name that is too long for its slot" '.roles[0].short = "A name of thirty characters ..."'
expect 8 "a day that no month has" '.upstream[0].merged = "2026-02-30"'
expect 8 "a day past the axis" '.upstream[0].merged = "2029-01-01"'
expect 8 "a role that starts before the axis" '.roles[0].from = 2016'
expect 9 "merged pull requests out of order" '.upstream |= [.[1], .[0]] + .[2:]'
expect 9 "a merged pull request twice" '.upstream |= [.[0]] + .'
expect 10 "a sentence given word for word with no seen date" "$greeting"'.seen = null'
expect 10 "a project line with no seen date" '.projects[0].seen = null'

folder=$work/true
mkdir -p "$folder/img"
cp -r "$here/data" "$folder/data"
run 0 "the data as it is" "$folder"
for file in README.md segments.json img/work-light.svg img/work-dark.svg img/upstream-light.svg img/upstream-dark.svg \
  img/learning-light.svg img/learning-dark.svg; do
  cmp "$folder/$file" "$here/$file"
done
echo "the committed page and figures are what the program writes"
