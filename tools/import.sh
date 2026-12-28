# shellcheck shell=bash
# Reads the public pages that the figures draw from and writes data/snapshot.json. Then tests each row of
# data/profile.json that is given word for word against the page it cites.
# Usage: just import, in this repository's folder. It is the one step that reads the network. It sends no token,
# so GitHub cannot answer with a private repository.
# Exit status: 0 if the snapshot is written and every word holds. 5 if a read failed, gave part of its answer or
# lacks a merged pull request that the last snapshot holds, and then nothing is changed. 6 if the snapshot is
# written and a row that is given word for word no longer holds.
unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN
# sort and join have to agree on the order.
export LC_ALL=C
today=${IMPORT_DATE:-$(date -u +%F)}
profile=data/profile.json
[ -f "$profile" ] || { echo "error: run this in the repository's folder" >&2; exit 5; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/read"
: > "$work/log"
login=$(jq -r .person.login "$profile")

stop() { echo "tools/import.sh: $*" >&2; exit 5; }

# host_of ADDRESS: its host.
host_of() {
  local rest=${1#*://}
  echo "${rest%%[/?#]*}"
}

# fetch ADDRESS: puts it into a file and prints the file's name. It asks for each address once. An answer from
# another host is refused, because a page that asks for a sign-in answers too. Each read is logged with its hash.
fetch() {
  local file last
  file=$work/read/$(sha256sum <<< "$1" | cut -c1-16)
  if [ ! -e "$file" ]; then
    last=$(curl -q --fail --silent --show-error --location --max-time 60 --retry 2 --output "$work/answer" \
      --write-out '%{url_effective}' "$1") || return 1
    if [ "$(host_of "$last")" != "$(host_of "$1")" ]; then
      echo "$1 leads to $(host_of "$last")" >&2
      return 1
    fi
    mv "$work/answer" "$file"
    printf '%s\t%s\n' "$1" "$(sha256sum < "$file" | cut -d' ' -f1)" >> "$work/log"
  fi
  echo "$file"
}

# GitHub allows 60 reads an hour from one address with no token, and this run takes four. Another job on this
# host reads in the same hour, so the run stops when fewer than 12 are left.
curl -q --fail --silent --show-error --max-time 60 --output "$work/limit" https://api.github.com/rate_limit || stop "the rate limit does not answer"
left=$(jq .resources.core.remaining "$work/limit")
[ "$left" -ge 12 ] || stop "only $left reads are left in this hour"
[ "$(jq .resources.search.remaining "$work/limit")" -ge 2 ] || stop "no search is left in this minute"

# Her public repositories that are not forks. A row that GitHub does not mark public is dropped here, and the
# program refuses one too.
: > "$work/repos.jsonl"
page=1
while :; do
  file=$(fetch "https://api.github.com/users/$login/repos?type=owner&per_page=100&page=$page") || stop "page $page of the repositories does not answer"
  jq -c '.[] | select(.fork == false and .private == false and .visibility == "public" and .owner.login == $login)
    | {name, language, topics: (.topics | sort), stars: .stargazers_count, pushed: .pushed_at[:10], visibility,
       description}' --arg login "$login" "$file" >> "$work/repos.jsonl"
  [ "$(jq length "$file")" = 100 ] || break
  page=$((page + 1))
  [ "$page" -le 10 ] || stop "more than ten pages of repositories"
done

# The year of contributions, as her public calendar shows it: a count for each day and no name.
file=$(fetch "https://github.com/users/$login/contributions") || stop "the calendar does not answer"
tr '\n' ' ' < "$file" > "$work/calendar"
grep -oE '<td[^>]*data-date="[0-9-]+"[^>]*id="contribution-day-component-[0-9-]+"' "$work/calendar" |
  sed -E 's/.*data-date="([0-9-]+)".*id="([^"]+)"/\2\t\1/' | sort > "$work/cells"
grep -oE '<tool-tip[^>]*for="contribution-day-component-[0-9-]+"[^>]*>[^<]*</tool-tip>' "$work/calendar" |
  sed -E 's/.*for="([^"]+)"[^>]*> *(No|[0-9,]+) contributions?.*/\1\t\2/; s/\tNo$/\t0/; s/,//g' | sort > "$work/counts"
join -t $'\t' "$work/cells" "$work/counts" | cut -f2,3 | sort > "$work/days"
[ "$(wc -l < "$work/days")" = "$(wc -l < "$work/cells")" ] || stop "a day of the calendar has no count"
headline=$(grep -oE '[0-9,]+ +contributions? +in the last year' "$work/calendar" | head -1 | sed -E 's/ .*//; s/,//g')
sum=$(awk -F '\t' '{ sum += $2 } END { print sum + 0 }' "$work/days")
[ -n "$headline" ] && [ "$sum" = "$headline" ] || stop "the days add up to $sum and the calendar says ${headline:-nothing}"

# Pull requests of hers that other people's public repositories merged. Her own organizations are left out.
# Only a repository on the list in data/profile.json is kept by name. The others are counted.
own=$(jq -r '[.upstream.own[] | "+-org%3A" + .] | join("")' "$profile")
: > "$work/merges.jsonl"
page=1
while :; do
  file=$(fetch "https://api.github.com/search/issues?q=is%3Apr+is%3Amerged+author%3A$login+-user%3A$login$own&per_page=100&page=$page") \
    || stop "the search for merged pull requests does not answer"
  # GitHub can answer 200 with part of the result, and says so.
  [ "$(jq '.incomplete_results' "$file")" = false ] || stop "the search for merged pull requests gave part of its answer"
  [ "$page" != 1 ] || found=$(jq '.total_count' "$file")
  jq -c '.items[] | {repository: (.repository_url | sub(".*/repos/"; "")), number, merged: .pull_request.merged_at[:10]}' "$file" >> "$work/merges.jsonl"
  [ "$(jq '.items | length' "$file")" = 100 ] || break
  page=$((page + 1))
  [ "$page" -le 5 ] || stop "more than five pages of merged pull requests"
done
[ "$(wc -l < "$work/merges.jsonl")" = "$found" ] || stop "the search counts $found merged pull requests and gave $(wc -l < "$work/merges.jsonl")"
# A merged pull request stays merged. So each one that the last snapshot holds, in a project that the profile
# still lists, has to be in this read. If a project was renamed or removed, a pull request mends the snapshot.
if [ -f data/snapshot.json ]; then
  missing=$(jq -r -n --slurpfile last data/snapshot.json --slurpfile merges "$work/merges.jsonl" --slurpfile profile "$profile" '
    ($profile[0].upstream.projects | map(ascii_downcase)) as $listed
    | ($merges | map("\(.repository | ascii_downcase)#\(.number)")) as $read
    | [$last[0].merges[]? | select(.repository | ascii_downcase | IN($listed[])) | "\(.repository)#\(.number)"
        | select((ascii_downcase | IN($read[])) | not)] | join(" ")') || stop "the last snapshot could not be read"
  [ -z "$missing" ] || stop "the search lacks a merged pull request that the last snapshot holds: $missing"
fi

# Her five newest posts.
file=$(fetch "https://transscendsurvival.org/feed.json") || stop "the feed does not answer"
jq -c '[.items[] | {title, url, date: .date_published[:10]}] | sort_by(.date) | reverse | .[:5]' "$file" > "$work/posts.json"

jq -S -n --arg today "$today" --slurpfile profile "$profile" --slurpfile repos "$work/repos.jsonl" \
  --slurpfile merges "$work/merges.jsonl" --slurpfile posts "$work/posts.json" --rawfile days "$work/days" --rawfile log "$work/log" '
  ($profile[0].upstream.projects | map(ascii_downcase)) as $listed
  | ($merges | map(select(.repository | ascii_downcase | IN($listed[])))) as $kept
  | ($merges | map(select(.repository | ascii_downcase | IN($listed[]) | not))) as $held
  | {
      schema: 1,
      as_of: $today,
      repos: ($repos | map(del(.description)) | sort_by(.name | ascii_downcase)),
      days: ($days | split("\n") | map(select(length > 0) | split("\t") | {date: .[0], count: (.[1] | tonumber)})),
      merges: ($kept | sort_by(.merged, .repository, .number)),
      held: {merges: ($held | length), repositories: ($held | map(.repository) | unique | length)},
      posts: $posts[0],
      read: ($log | split("\n") | map(select(length > 0) | split("\t") | {address: .[0], sha256: .[1], date: $today}))
    }' > "$work/snapshot.json"
[ "$(jq '.repos | length' "$work/snapshot.json")" -gt 0 ] || stop "no repository was read"
cp "$work/snapshot.json" data/snapshot.json
echo "data/snapshot.json: $(jq -r '"\(.repos | length) repositories, \(.days | length) days, \(.merges | length) merges, \(.posts | length) posts"' data/snapshot.json), read on $today"
[ "$(jq '.held.merges' data/snapshot.json)" = 0 ] || echo "held: $(jq -r '"\(.held.merges) merges in \(.held.repositories) repositories that the list does not name"' data/snapshot.json)"

# ---- The words. A difference is reported and does not stop the snapshot.
broken=0
differs() { echo "differs: $*" >&2; broken=1; }

# The text of a page: its tags are out, and the five characters that HTML spells are back.
text_of() {
  tr '\n' ' ' < "$1" | sed -E 's/<!--[^>]*-->//g; s/<[^>]*>//g; s/[[:space:]]+/ /g;
    s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/'"'"'/g; s/&amp;/\&/g'
}

# Every address that the page links answers itself.
while read -r url; do
  fetch "$url" > /dev/null || differs "$url does not answer itself"
done < <(jq -r '[.links[].url, (.chips[] | .url // empty)] | map(select(startswith("https://") and (contains("/issues/new?") | not))) | unique[]' "$profile")

# holds LINE ADDRESS: a line that is given word for word is on its page. A repository's own line is its
# description. A line from an earlier commit of this repository is read as that commit's file has it.
holds() {
  local line=$1 url=$2 file found
  case $url in
    https://github.com/"$login"/"$login"/blob/*)
      file=$(fetch "https://raw.githubusercontent.com/$login/$login/${url#*/blob/}") || { differs "$url does not answer"; return; }
      grep -F -- "$line" "$file" > /dev/null || differs "$url does not hold: $line" ;;
    https://github.com/"$login"/*)
      found=$(jq -r --arg name "${url##*/}" 'select(.name == $name) | .description' "$work/repos.jsonl")
      [ "$found" = "$line" ] || differs "$url does not have the description: $line" ;;
    *)
      file=$(fetch "$url") || { differs "$url does not answer"; return; }
      text_of "$file" | grep -F -- "$line" > /dev/null || differs "$url does not hold: $line" ;;
  esac
}
while IFS=$'\t' read -r url line; do
  holds "$line" "$url"
done < <(jq -r '((.sentences[] | select(.kind == "verbatim") | [.by[0], .text]), (.projects[] | [.by[0], .line]),
  (.typing as $typing | $typing.lines[] | [$typing.by[0], (. | gsub("\\+"; "%2B") | gsub(" "; "+") | gsub("\\|"; "%7C") | gsub("/"; "%2F"))]),
  [.note.by[0], "### " + .note.heading]) | join("\t")' "$profile")

# The founder bio is the one that the firm prints.
file=$(fetch "$(jq -r '.note.bio_by' "$profile")") || differs "the firm's page of people does not answer"
if [ -e "${file:-}" ]; then
  text_of "$file" | grep -F -- "$(jq -r '.note.bio' "$profile")" > /dev/null || differs "the firm's page no longer prints the bio in the data"
fi

[ $broken = 0 ] || exit 6
echo "every row that is given word for word holds"
