#!/usr/bin/env bash
# Runs the program on data that breaks one rule at a time. Each run must give that rule's exit status and
# write no file. Data that a day can bring, such as a post's title with a bracket or a dash, more repositories
# or a year of another length, must give a page. A last run on the true data must write the committed page, figures and
# certificate, byte for byte.
# Usage: tools/refusals.sh PROGRAM
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
program=$(realpath "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
count=0
# One sentence that is given word for word.
greeting='(.sentences[] | select(.id == "t3"))'

# expect STATUS WHAT FILE FILTER: one data file through that jq filter, and the other two as they are.
expect() {
  local status=$1 what=$2 file=$3 filter=$4 folder
  count=$((count + 1))
  folder=$work/$count
  mkdir -p "$folder/data" "$folder/img/chips" "$folder/built"
  cp "$here"/data/*.json "$folder/data/"
  jq "$filter" "$here/data/$file.json" > "$folder/data/$file.json"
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

# accepts WHAT FILE FILTER OUTPUT TEXT: the program takes the data through that filter, and that output holds the text.
accepts() {
  local what=$1 file=$2 filter=$3 output=$4 text=$5 folder
  count=$((count + 1))
  folder=$work/$count
  mkdir -p "$folder/data" "$folder/img/chips" "$folder/built"
  cp "$here"/data/*.json "$folder/data/"
  jq "$filter" "$here/data/$file.json" > "$folder/data/$file.json"
  run 0 "$what" "$folder"
  grep -qF -- "$text" "$folder/$output" || { echo "tools/refusals.sh: $output lacks $text: $what" >&2; exit 1; }
}

mkdir -p "$work/none/img/chips" "$work/none/built"
run 1 "no data file" "$work/none"
mkdir -p "$work/cut/data" "$work/cut/img/chips" "$work/cut/built"
cp "$here"/data/*.json "$work/cut/data/"
head -c 300 "$here/data/profile.json" > "$work/cut/data/profile.json"
run 2 "JSON that stops early" "$work/cut"
expect 3 "a profile of another schema" profile '.schema = 1'
expect 3 "a snapshot with no day of reading" snapshot 'del(.as_of)'
expect 3 "a width that is text" profile '.photo.width = "672"'
expect 3 "a sentence with no place in the layout" profile '.sentences += [.sentences[0] | .id = "t9"]'
expect 3 "a sentence that the layout names and the data lacks" profile '.sentences |= map(select(.id != "n3"))'
expect 3 "a palette with no ink for a role" palette 'del(.roles.now)'
expect 3 "a chip in a hue that is no role" profile '.chips[0].hue = "teal"'
expect 4 "a label with a closing bracket" profile '.links[0].label = "a]b"'
expect 4 "an address with a space" profile '.links[0].url = "https://xoxd.ai/a b"'
expect 4 "a sentence with a closing bracket" profile "$greeting"'.text = "Nice ] to meet you"'
expect 4 "a post whose address has a closing parenthesis" snapshot '.posts[0].url = "https://xoxd.ai/a)b"'
expect 4 "a chip whose address has a closing parenthesis" profile '.chips[0].url = "https://xoxd.ai/a)b"'
expect 5 "a sentence that names a link the data lacks" profile "$greeting"'.text = "See {nowhere}."'
expect 6 "a sentence with an em dash" profile "$greeting"'.text = "Nice \u2014 to meet you"'
expect 6 "a role with an en dash" profile '.roles[0].role = "First \u2013 fellow"'
expect 6 "a typed line with an en dash" profile '.typing.lines[0] = "Full Stack \u2013 Engineer"'
expect 7 "a short name that is too long for its slot" profile '.roles[0].short = "A name of thirty characters ..."'
expect 8 "a merge on a day that no month has" snapshot '.merges[0].merged = "2026-02-30"'
expect 8 "a merge after the day of reading" snapshot '.merges[-1].merged = "2027-01-01"'
expect 8 "a role that starts before the axis" profile '.roles[0].from = 2016'
expect 8 "a push on a day that no month has" snapshot '.repos[0].pushed = "2026-13-01"'
expect 9 "merged pull requests out of order" snapshot '.merges |= [.[1], .[0]] + .[2:]'
expect 9 "a merged pull request twice" snapshot '.merges |= [.[0]] + .'
expect 9 "repositories out of order" snapshot '.repos |= [.[1], .[0]] + .[2:]'
expect 10 "a sentence given word for word with no seen date" profile "$greeting"'.seen = null'
expect 10 "a project line with no seen date" profile '.projects[0].seen = null'
expect 20 "a merge into a project that the profile does not list" snapshot '.merges[0].repository = "someone/else"'
expect 21 "a repository that is not public" snapshot '.repos[0].visibility = "private"'
expect 22 "a text ink too faint against its ground" palette '.roles.soft.light = "#c0c8d0"'
expect 22 "a mark too faint against its ground" palette '.roles.now.dark = "#20262e"'
expect 25 "a project of the table that the snapshot lacks" snapshot '.repos |= map(select(.name != "quickchpl"))'
expect 26 "a day missing from the year" snapshot 'del(.days[100])'
expect 26 "a year that ends before the day of reading" snapshot '.as_of = "2026-12-29"'
expect 28 "a typed line too long for the canvas" profile '.typing.lines[0] = ("word " * 20)'

# What a day can bring. A title is printed as her feed gives it, with each character that Markdown or HTML would
# read, and each dash, as a character reference.
accepts "a post whose title has brackets, a tag and a dash" snapshot '.posts[0].title = "a]b [c] <i>d & e</i> \u2014 f \u2013 g"' \
  README.md '[a&#93;b &#91;c&#93; &#60;i&#62;d &#38; e&#60;/i&#62; &#8212; f &#8211; g]('
# The key under the chart. With ten repositories or more in each family it keeps its one row. With names too
# long for one row it takes a second, and the figure grows by that row.
more='def more(n; language; tag): [range(0; n) | {name: "zz-\(tag)-\(. + 100)", language: language, topics: [], stars: 0, pushed: "2020-01-01", visibility: "public"}];'
accepts "ten repositories or more in each family" snapshot \
  "$more"' .repos |= (. + more(3; "Shell"; "sh") + more(3; "Chapel"; "ch") + more(8; "Perl"; "pl") | sort_by(.name | ascii_downcase))' \
  img/map-light.svg 'viewBox="0 0 840 536"'
accepts "a key too long for one row" profile '.families[5].short = "another language, or none"' \
  img/map-light.svg 'viewBox="0 0 840 556"'

# GitHub's calendar starts on the Sunday 52 weeks before the week of the read, so a year holds 365 days on a
# Sunday and 371 on a Saturday. Each shape gives a page.
year='def year(first; last): .as_of = last | .days = [range((first + "T00:00:00Z" | fromdate); (last + "T00:00:00Z" | fromdate) + 1; 86400) | {date: (todate[:10]), count: 5}];'
accepts "a year read on a Sunday, of 365 days" snapshot "$year"' year("2026-01-04"; "2027-01-03")' README.md '| The year | 1,825 | 365 |'
accepts "a year read on a Saturday, of 371 days" snapshot "$year"' year("2025-12-28"; "2027-01-02")' README.md '| The year | 1,855 | 371 |'

folder=$work/true
mkdir -p "$folder/img/chips" "$folder/built"
cp -r "$here/data" "$folder/data"
run 0 "the data as it is" "$folder"
written=$(cd "$folder" && find . -type f ! -path './data/*' | sort)
[ "$(wc -l <<< "$written")" = 49 ] || { echo "tools/refusals.sh: the program wrote $(wc -l <<< "$written") files, not 49" >&2; exit 1; }
while read -r file; do
  cmp "$folder/$file" "$here/$file"
done <<< "$written"
echo "the committed page, figures and certificate are what the program writes"
