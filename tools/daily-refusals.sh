#!/usr/bin/env bash
# Shows what tools/daily.sh commits and what it refuses, in a scratch repository with the read, the build and
# the tests replaced by stand-ins. A day with new data gives one commit of the snapshot and the built files.
# A read that brings the same data gives no commit. A change outside that scope, a file that is moved, added or
# removed, a clone off its branch, a plan that names the compiler, a failed test, a private name, an empty list
# of private names and an unsigned commit each give their status and no commit. A private name that is one
# word of a public repository's name does not stop the day. A run that was killed is mended by the next, and a
# branch that moves under the day gets one more try.
# Usage: tools/daily-refusals.sh, with git and jq on PATH. Signing is off in the scratch repository alone.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# The scratch repository has a configuration of its own, so that the host's is neither read nor written.
export HOME=$work GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_SYSTEM=/dev/null LC_ALL=C
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE
git config --global user.name "A scratch repository"
git config --global user.email "scratch@example.invalid"
git config --global commit.gpgsign false
git config --global init.defaultBranch main
git config --global advice.detachedHead false

git init --quiet --bare "$work/origin.git"
git clone --quiet "$work/origin.git" "$work/clone" 2> /dev/null
mkdir -p "$work/clone"/{data,img/chips,built,src,kit/src,tools}
cp "$here"/data/*.json "$work/clone/data/"
cp "$here/img/heron.png" "$work/clone/img/"
cp "$here/tools/daily.sh" "$work/clone/tools/"
echo 'the program' > "$work/clone/src/main.rt"
echo 'the kit' > "$work/clone/kit/src/svg.rt"
echo 'the page of day 0' > "$work/clone/README.md"
echo '[]' > "$work/clone/segments.json"
echo 'a figure of day 0' | tee "$work/clone/img/map-light.svg" "$work/clone/img/chips/blog-light.svg" > "$work/clone/built/Built.antt"
git -C "$work/clone" add -A
git -C "$work/clone" commit --quiet -m "The scratch page"
git -C "$work/clone" push --quiet origin HEAD:main

# The stand-ins. The read adds a star to the first repository. The build prints that count into each built file.
mkdir "$work/bin"
# A sandbox has no /usr/bin/env, so each stand-in names the Bash that runs this script.
stand_in() { printf '#!%s\nset -euo pipefail\n%s\n' "$BASH" "$2" > "$work/bin/$1"; chmod +x "$work/bin/$1"; }
bump='jq ".repos[0].stars += 1" data/snapshot.json > data/snapshot.new && mv data/snapshot.new data/snapshot.json'
stand_in plan-warm 'echo "this derivation will be built: /nix/store/x-profile-page.drv"'
stand_in plan-cold 'echo "these derivations will be built: /nix/store/x-antt.drv /nix/store/y-profile-page.drv"'
stand_in read-new "$bump"
stand_in read-same 'true'
stand_in read-fails 'exit 5'
stand_in read-words "$bump; exit 6"
stand_in read-and-program "$bump; echo changed >> src/main.rt"
stand_in read-and-profile "$bump; echo >> data/profile.json"
stand_in read-and-kit "$bump; echo changed >> kit/src/svg.rt"
stand_in read-and-photo "$bump; echo changed >> img/heron.png"
stand_in read-and-new-file "$bump; echo new > tools/new.sh"
stand_in read-and-move "$bump; mv src/main.rt built/main.rt"
stand_in read-and-new-figure "$bump; echo new > img/new-light.svg"
stand_in read-and-fewer "$bump; rm segments.json"
stand_in read-and-mode "$bump; chmod +x img/map-light.svg"
# A new public repository whose name holds two words that the stand-in below lists as private names.
stand_in read-and-public "$bump; jq '.repos += [.repos[0] | .name = \"harbor.example.space\"] | .repos += [.repos[0] | .name = \"kite-juggling\"]' data/snapshot.json > data/snapshot.new && mv data/snapshot.new data/snapshot.json"
# The build prints the star count, a word and the name of each repository, as the page's tables do.
# shellcheck disable=SC2016
stand_in write 'stars=$(jq .repos[0].stars data/snapshot.json)
for file in README.md img/map-light.svg img/chips/blog-light.svg built/Built.antt; do
  { echo "stars $stars quietword"; jq -r ".repos[] | \"| [\(.name)](https://github.com/someone/\(.name)) named \(.name).\"" data/snapshot.json; } > "$file"
done'
stand_in check-passes 'true'
stand_in check-fails 'false'
stand_in private-none 'echo not-on-the-page'
stand_in private-on-the-page 'echo quietword'
stand_in private-unread 'exit 1'
stand_in private-empty 'true'
stand_in private-inside-public 'printf "%s\n" example kite harbor.example.space'
# The tests push a commit of another hand to origin, once, so that the day's first push is refused.
stand_in check-and-race "[ -e '$work/raced' ] && exit 0
touch '$work/raced'
git clone --quiet '$work/origin.git' '$work/other' 2> /dev/null
git -C '$work/other' commit --quiet --allow-empty -m 'A commit of another hand'
git -C '$work/other' push --quiet origin HEAD:main"

# expect STATUS COMMITS WHAT [NAME=VALUE]...: one day in the clone with those stand-ins. COMMITS is how many
# commits origin gains. After a day the clone must be clean, whatever the status.
expect() {
  local status=$1 commits=$2 what=$3 got=0 before after
  shift 3
  before=$(git -C "$work/origin.git" rev-list --count main)
  (cd "$work/clone" && env DAILY_PLAN="$work/bin/plan-warm" DAILY_IMPORT="$work/bin/read-new" DAILY_WRITE="$work/bin/write" \
    DAILY_CHECK="$work/bin/check-passes" DAILY_PRIVATE="$work/bin/private-none" DAILY_UNSIGNED=1 "$@" tools/daily.sh) \
    > "$work/log" 2>&1 || got=$?
  after=$(git -C "$work/origin.git" rev-list --count main)
  if [ "$got" != "$status" ] || [ "$((after - before))" != "$commits" ]; then
    cat "$work/log" >&2
    echo "tools/daily-refusals.sh: exit $got and $((after - before)) commits, not $status and $commits: $what" >&2
    exit 1
  fi
  echo "exit $status and $commits commits, as it should be: $what"
}
clean() {
  [ -z "$(git -C "$work/clone" status --porcelain)" ] || { echo "tools/daily-refusals.sh: the clone is not clean after: $1" >&2; exit 1; }
  [ "$(git -C "$work/clone" rev-parse HEAD)" = "$(git -C "$work/origin.git" rev-parse main)" ] \
    || { echo "tools/daily-refusals.sh: the clone is not at origin's head after: $1" >&2; exit 1; }
}

expect 0 1 "a day with new data"
clean "a day with new data"
[ "$(git -C "$work/origin.git" log -1 --format=%s main)" = "data(profile): refresh the figures to $(jq -r .as_of "$here/data/snapshot.json") (TIN-4675)" ] \
  || { echo "tools/daily-refusals.sh: the commit has another message" >&2; exit 1; }
changed=$(git -C "$work/origin.git" diff --name-only main~1 main | sort | tr '\n' ' ')
[ "$changed" = "README.md built/Built.antt data/snapshot.json img/chips/blog-light.svg img/map-light.svg " ] \
  || { echo "tools/daily-refusals.sh: the commit changed $changed" >&2; exit 1; }
echo "the commit holds the snapshot and the built files, and nothing else"

for case in "0 0 a day with no new data|read-same" "5 0 a read that fails|read-fails" "6 1 new data and a word for word row that differs|read-words" \
  "3 0 a change to the program|read-and-program" "3 0 a change to the profile data|read-and-profile" \
  "3 0 a change to the kit|read-and-kit" "3 0 a change to the photo|read-and-photo" "3 0 a new script|read-and-new-file" \
  "3 0 a source file moved among the built files|read-and-move" "3 0 a figure that no day can add|read-and-new-figure" \
  "3 0 a built file that is removed|read-and-fewer" "3 0 a figure that turns into a program|read-and-mode"; do
  what=${case%|*}
  read -r status commits what <<< "$what"
  expect "$status" "$commits" "$what" DAILY_IMPORT="$work/bin/${case#*|}"
  clean "$what"
done
expect 4 0 "a plan that names the compiler" DAILY_PLAN="$work/bin/plan-cold"
clean "a plan that names the compiler"
expect 4 0 "a test that fails" DAILY_CHECK="$work/bin/check-fails"
clean "a test that fails"
expect 7 0 "a private repository's name in what the day adds" DAILY_PRIVATE="$work/bin/private-on-the-page"
clean "a private name"
expect 7 0 "private names that could not be read" DAILY_PRIVATE="$work/bin/private-unread"
clean "private names unread"
expect 7 0 "an empty list of private names" DAILY_PRIVATE="$work/bin/private-empty"
clean "private names empty"
expect 0 1 "a private name that is one word of a new public repository's name" DAILY_IMPORT="$work/bin/read-and-public" \
  DAILY_PRIVATE="$work/bin/private-inside-public"
clean "a private name inside a public one"
expect 0 2 "a branch that moves under the day, which gets one more try" DAILY_CHECK="$work/bin/check-and-race"
clean "a branch that moved"
expect 4 0 "a commit that is not signed" DAILY_UNSIGNED=0
clean "an unsigned commit"

git -C "$work/clone" checkout --quiet -b other
expect 3 0 "a clone that is not on its branch"
git -C "$work/clone" checkout --quiet main
git -C "$work/clone" branch --quiet -D other
echo changed >> "$work/clone/src/main.rt"
expect 3 0 "a tree that is not clean"
git -C "$work/clone" checkout --quiet -- src/main.rt
git -C "$work/clone" commit --quiet --allow-empty -m "A commit that origin lacks"
expect 3 0 "a clone ahead of origin"
git -C "$work/clone" reset --quiet --hard origin/main

# A run that was killed leaves its marker, a tree that is not clean and a commit that origin lacks. The next run
# puts the clone back and does the day's work. A marker of a process that still runs stops the day.
marker=$work/clone/.git/daily-running
true &
gone=$!
wait "$gone"
echo "$gone" > "$marker"
echo changed >> "$work/clone/src/main.rt"
git -C "$work/clone" commit --quiet --allow-empty -m "A commit that the killed run made"
echo changed >> "$work/clone/README.md"
expect 0 1 "a run after one that was killed"
clean "a run after one that was killed"
[ ! -e "$marker" ] || { echo "tools/daily-refusals.sh: the marker is left after a run" >&2; exit 1; }
echo "$$" > "$marker"
expect 3 0 "a run while another is at work"
rm "$marker"
clean "a run while another is at work"
echo "tools/daily-refusals.sh: every case held"
