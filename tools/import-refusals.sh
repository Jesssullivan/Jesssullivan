#!/usr/bin/env bash
# Shows what tools/import.sh does with part of an answer, with the network replaced by a stand-in for curl that
# serves files. The files are the committed snapshot, put back into the shapes that GitHub and the blog answer
# with. A whole answer gives the snapshot back. A search that says it is incomplete, one that counts more than
# it gives and one that lacks a merged pull request of the last snapshot each exit 5 and leave the snapshot.
# Usage: tools/import-refusals.sh, with jq on PATH.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export LC_ALL=C
login=$(jq -r .person.login "$here/data/profile.json")
last=$here/data/snapshot.json
day=$(jq -r .as_of "$last")

mkdir -p "$work/bin" "$work/served"
echo '{"resources": {"core": {"remaining": 60}, "search": {"remaining": 10}}}' > "$work/served/limit"
jq --arg login "$login" '[.repos[] | {name, language, topics, stargazers_count: .stars, pushed_at: (.pushed + "T00:00:00Z"),
  visibility, private: false, fork: false, owner: {login: $login}, description: null}]' "$last" > "$work/served/repos"
{
  jq -r '.days | to_entries[] | "<td data-date=\"\(.value.date)\" id=\"contribution-day-component-0-\(.key)\"></td>"
    + "<tool-tip for=\"contribution-day-component-0-\(.key)\">\(if .value.count == 0 then "No" else .value.count end) contributions on a day.</tool-tip>"' "$last"
  jq -r '"<h2>\([.days[].count] | add) contributions in the last year</h2>"' "$last"
} > "$work/served/calendar"
jq '{items: [.posts[] | {title, url, date_published: (.date + "T00:00:00Z")}]}' "$last" > "$work/served/feed"
jq '{total_count: (.merges | length), incomplete_results: false, items: [.merges[]
  | {repository_url: ("https://api.github.com/repos/" + .repository), number, pull_request: {merged_at: (.merged + "T00:00:00Z")}}]}' "$last" > "$work/whole"

# The stand-in for curl: it serves the file for an address that it knows, and fails on any other.
cat > "$work/bin/curl" <<END
#!$BASH
set -euo pipefail
output='' address=''
while [ \$# -gt 0 ]; do
  case \$1 in
    --output) output=\$2; shift ;;
    --write-out | --max-time | --retry) shift ;;
    -*) ;;
    *) address=\$1 ;;
  esac
  shift
done
case \$address in
  https://api.github.com/rate_limit) file=limit ;;
  https://api.github.com/users/*/repos\\?*) file=repos ;;
  https://github.com/users/*/contributions) file=calendar ;;
  https://api.github.com/search/issues\\?*) file=search ;;
  https://transscendsurvival.org/feed.json) file=feed ;;
  *) exit 22 ;;
esac
cp "$work/served/\$file" "\$output"
printf '%s' "\$address"
END
chmod +x "$work/bin/curl"

# expect STATUS WHAT FILTER: one read with the search's answer through that jq filter. With status 5 the
# snapshot has to stay as it was, byte for byte.
expect() {
  local status=$1 what=$2 filter=$3 got=0
  rm -rf "$work/run"
  mkdir -p "$work/run/data"
  cp "$here"/data/*.json "$work/run/data/"
  jq "$filter" "$work/whole" > "$work/served/search"
  (cd "$work/run" && PATH="$work/bin:$PATH" IMPORT_DATE=$day "$BASH" -euo pipefail "$here/tools/import.sh") > "$work/log" 2>&1 || got=$?
  [ "$got" = "$status" ] || { cat "$work/log" >&2; echo "tools/import-refusals.sh: exit $got, not $status: $what" >&2; exit 1; }
  if [ "$status" = 5 ] && ! cmp -s "$work/run/data/snapshot.json" "$last"; then
    echo "tools/import-refusals.sh: the snapshot changed: $what" >&2
    exit 1
  fi
  echo "exit $status, as it should be: $what"
}

# The stand-in serves no page of words, so a whole read ends with 6: the snapshot is written and the words differ.
expect 6 "a whole answer" '.'
# The files hold no merge that the snapshot only counts, and the feed's order within a day is its own.
same='del(.read, .held) | .posts |= sort_by(.url)'
[ "$(jq -S "$same" "$work/run/data/snapshot.json")" = "$(jq -S "$same" "$last")" ] \
  || { echo "tools/import-refusals.sh: a whole answer gave another snapshot" >&2; exit 1; }
echo "a whole answer gives the snapshot back"
expect 5 "a search that says it is incomplete and gives nothing" '.incomplete_results = true | .items = []'
expect 5 "a search that says it is incomplete and gives all but four" '.incomplete_results = true | .items |= .[4:]'
expect 5 "a search that counts more than it gives" '.items |= .[:3]'
expect 5 "a search that lacks a merged pull request of the last snapshot" '.items |= .[1:] | .total_count -= 1'
echo "tools/import-refusals.sh: every case held"
