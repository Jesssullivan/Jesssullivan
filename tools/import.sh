# shellcheck shell=bash
# Reads each public address that the data cites, and tests the data against it. If every test holds, it writes
# the date into data/profile.json, and each address with its sha256 and that date into data/sources.json.
# On a difference it lists each one and writes nothing. It never writes the page: `just write` does that.
# Usage: just import, in this repository's folder. It is the one step that reads the network, and it needs no token.
today=$(date +%F)
data=data/profile.json
[ -f "$data" ] || { echo "error: run this in the repository's folder" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
broken=0
differs() { echo "differs: $*" >&2; broken=1; }

# fetch ADDRESS: puts it into a file, notes its hash and prints the file's name. It asks for each address once.
fetch() {
  local file
  file=$work/$(sha256sum <<< "$1" | cut -c1-16)
  if [ ! -e "$file" ]; then
    curl --fail --silent --show-error --location --max-time 60 --retry 2 --output "$file" "$1" || return 1
    jq -n --arg url "$1" --arg sha256 "$(sha256sum "$file" | cut -c1-64)" --arg read "$today" \
      '{url: $url, sha256: $sha256, read: $read}' >> "$work/sources"
  fi
  echo "$file"
}

# The text of a page: its tags are out, and the five characters that HTML spells are back.
text_of() {
  tr '\n' ' ' < "$1" | sed -E 's/<!--[^>]*-->//g; s/<[^>]*>//g;
    s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/'"'"'/g; s/&amp;/\&/g'
}

# Every address that the page links or a row names answers.
while read -r url; do
  fetch "$url" > "$work/file" || differs "$url does not answer"
done < <(jq -r '[(.links[].url | select(startswith("https://"))), (.. | .by? // empty | .[]? | sub("#.*"; ""))] | unique[]' "$data")

# A line that is given word for word is on its page. A repository's own line is its description.
holds() {
  local line=$1 url=$2 file
  case $url in
    https://github.com/*/*)
      file=$(fetch "https://api.github.com/repos/${url#https://github.com/}") || { differs "$url has no description"; return; }
      [ "$(jq -r .description "$file")" = "$line" ] || differs "$url does not have the description: $line" ;;
    *)
      file=$(fetch "$url") || return 0
      text_of "$file" | grep -F -- "$line" > /dev/null || differs "$url does not hold: $line" ;;
  esac
}
while IFS=$'\t' read -r url line; do
  holds "$line" "$url"
done < <(jq -r '((.sentences[] | select(.kind == "verbatim") | [.by[0], .text]), (.projects[] | [.by[0], .line])) | join("\t")' "$data")

# Each pull request is hers, and was merged on that day.
login=$(jq -r '.projects[0].repository | split("/")[0]' "$data")
while IFS=$'\t' read -r repository number merged; do
  file=$(fetch "https://api.github.com/repos/$repository/pulls/$number") || { differs "$repository#$number does not answer"; continue; }
  found=$(jq -r '"\(.user.login) \(.merged_at // "never" | .[:10])"' "$file")
  [ "$found" = "$login $merged" ] || differs "$repository#$number is by and merged: $found"
done < <(jq -r '.upstream[] | [.repository, .number, .merged] | join("\t")' "$data")

# The six colours are the brand's.
file=$(fetch "$(jq -r '.by[0]' data/palette.json)") || differs "the palette does not answer"
[ ! -e "$file" ] || jq -e --slurpfile brand "$file" '
  [.name, .mark, .ink] | all(
    (.token | split(" and ") | map(split("-") as [$scale, $step] | $brand[0][$scale][$step])) == [.light, .dark])' \
  data/palette.json > /dev/null || differs "data/palette.json is not the brand's palette"

[ $broken = 0 ] || exit 1

jq --arg today "$today" '
  .as_of = $today
  | (.links[] | select(.url | startswith("https://"))).seen = $today
  | (.sentences[] | select(.kind == "verbatim")).seen = $today
  | .projects[].seen = $today
  | .upstream[].seen = $today' "$data" > "$work/profile.json"
jq -s 'sort_by(.url)' "$work/sources" > "$work/sources.json"
cp "$work/profile.json" "$data"
cp "$work/sources.json" data/sources.json
echo "every row holds: $(jq length data/sources.json) addresses read on $today"

# A newer pull request that a project of others merged is only listed. Whether the page shows it is a person's choice.
newest=$(jq -r '[.upstream[].merged] | max' "$data")
curl --fail --silent --show-error --max-time 60 --get https://api.github.com/search/issues --data per_page=100 \
  --data-urlencode "q=is:pr is:merged author:$login merged:>$newest -user:$login -org:xoxd-ai -org:Great-Falls-Tool-Bus" |
  jq -r '.items[] | "not in the data: \(.repository_url | sub(".*/repos/"; ""))#\(.number), merged \(.pull_request.merged_at[:10])"'
