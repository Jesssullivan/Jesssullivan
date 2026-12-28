#!/usr/bin/env bash
# The day's refresh: reads the public data again, builds the page and its figures, and makes one signed commit
# of the snapshot and the built files alone. It runs in a clone of its own, on a host of hers.
# Usage: tools/daily.sh, in a clean clone at the head of its branch.
#
# Exit status: 0 a commit was pushed, or the day brought no change. 3 the clone is not at its branch's head, or
# a path outside the day's scope changed. 4 the build, the tests, the commit or the push failed, or the plan
# names the compiler. 5 the read failed and nothing changed. 6 a commit was pushed and a word for word row no
# longer holds. 7 a private repository's name is in what the day adds.
#
# The variables, which tools/daily-refusals.sh sets and a host leaves alone: DAILY_BRANCH is the branch, main if
# unset. DAILY_PLAN, DAILY_IMPORT, DAILY_WRITE, DAILY_CHECK and DAILY_PRIVATE stand in for the plan, the read,
# the build, the tests and the list of private names. DAILY_UNSIGNED=1 lets a scratch repository commit unsigned.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 3
branch=${DAILY_BRANCH:-main}
say() { echo "tools/daily.sh: $1" >&2; }

# Puts the clone back at its branch's head, so that a failed day leaves yesterday's page.
restore() {
  git reset --quiet --hard "origin/$branch"
  git clean --quiet -fd
}
stop() { say "$2"; restore; exit "$1"; }

# Each step runs its stand-in when a variable names one.
plan() {
  if [ -n "${DAILY_PLAN:-}" ]; then "$DAILY_PLAN"; else nix build .#page --dry-run 2>&1; fi
}
read_data() {
  if [ -n "${DAILY_IMPORT:-}" ]; then "$DAILY_IMPORT"; else nix run .#import; fi
}
write() {
  local page
  if [ -n "${DAILY_WRITE:-}" ]; then
    "$DAILY_WRITE"
    return
  fi
  page=$(nix build .#page --no-link --print-out-paths) || return 1
  find img -name '*.svg' -delete
  mkdir -p img/chips built
  install -m 644 -t . "$page/README.md" "$page/segments.json" && install -m 644 -t img "$page"/img/*.svg \
    && install -m 644 -t img/chips "$page"/img/chips/*.svg && install -m 644 -t built "$page/built/Built.antt"
}
check() {
  if [ -n "${DAILY_CHECK:-}" ]; then "$DAILY_CHECK"; else nix flake check; fi
}
# The names of her private repositories, one on a line, read with the host's own login. They stay in memory.
private_names() {
  if [ -n "${DAILY_PRIVATE:-}" ]; then
    "$DAILY_PRIVATE"
  else
    gh api --paginate 'user/repos?visibility=private&affiliation=owner,organization_member&per_page=100' --jq '.[].name'
  fi
}

# Whether a changed path is one that a day may change.
in_scope() {
  case $1 in
    data/snapshot.json | README.md | segments.json | built/*) return 0 ;;
    img/chips/*.svg) [[ $1 != img/chips/*/* ]] ;;
    img/*.svg) [[ $1 != img/*/* ]] ;;
    *) return 1 ;;
  esac
}

day() {
  local words=0 status plan_text before as_of path names name added
  # 1. The clone is clean and at the head of its branch.
  git fetch --quiet origin "$branch" || { say "origin did not answer"; return 4; }
  [ "$(git symbolic-ref --short -q HEAD)" = "$branch" ] || { say "HEAD is not $branch"; return 3; }
  [ -z "$(git status --porcelain)" ] || { say "the tree is not clean"; return 3; }
  [ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$branch")" ] || { say "HEAD is not origin/$branch"; return 3; }

  # 2. The plan must not name the compiler: a cold build of it takes about 107 minutes.
  plan_text=$(plan) || stop 4 "the plan failed"
  if grep -qE -- '-(antt|rattle-library)\.drv' <<< "$plan_text"; then
    stop 4 "the plan names the compiler or the library, so their store paths are not reused"
  fi

  # 3. The read. Status 6 says that the snapshot is written and a word for word row differs.
  before=$(jq -S 'del(.as_of, .read)' data/snapshot.json)
  status=0
  read_data || status=$?
  case $status in
    0) ;;
    6) words=1 ;;
    *) stop 5 "the read failed with status $status, and nothing changed" ;;
  esac

  # 4. A day with no new data ends here, with no commit.
  if [ "$(jq -S 'del(.as_of, .read)' data/snapshot.json)" = "$before" ] && [ -z "$(git status --porcelain -- . ':!data/snapshot.json')" ]; then
    restore
    say "the data is as it was, so there is nothing to commit"
    return $((words * 6))
  fi

  # 5 and 6. The build, then every test on the staged tree.
  write || stop 4 "the build failed"
  git add -A
  check || stop 4 "a test failed"

  # 7. The scope: the snapshot and the built files, and nothing else.
  while IFS= read -r path; do
    in_scope "$path" || stop 3 "a path outside the day's scope changed: $path"
  done < <(git diff --cached --name-only "origin/$branch")

  # 8. No private repository's name is in what the day adds. A name of under 4 letters is not tried.
  names=$(private_names) || stop 7 "the private names could not be read"
  added=$(git diff --cached -U0 "origin/$branch" | grep -E '^\+' | grep -vE '^\+\+\+ ' || true)
  while IFS= read -r name; do
    [ "${#name}" -ge 4 ] || continue
    ! grep -qwF -- "$name" <<< "$added" || stop 7 "a private repository's name is in what the day adds"
  done <<< "$names"

  # 9. One commit, signed, through the hooks.
  as_of=$(jq -r .as_of data/snapshot.json)
  git commit --quiet -m "data(profile): refresh the figures to $as_of (TIN-4675)" || stop 4 "the commit failed"
  if [ "${DAILY_UNSIGNED:-}" != 1 ] && ! git verify-commit HEAD 2> /dev/null; then
    stop 4 "the commit is not signed"
  fi
  [ "$(git rev-list --count "origin/$branch..HEAD")" = 1 ] || stop 4 "more than one commit"

  # 10. The push, never forced.
  git push --quiet origin "HEAD:$branch" || { say "the push was refused"; restore; return 44; }
  say "pushed $(git rev-parse --short HEAD) to $branch for $as_of"
  # 11. After the push, a row that no longer holds is the seat's to mend, by a pull request.
  return $((words * 6))
}

status=0
day || status=$?
if [ "$status" = 44 ]; then
  # The branch moved under the day. One more try from the first step.
  say "one more try"
  status=0
  day || status=$?
  [ "$status" != 44 ] || status=4
fi
exit "$status"
