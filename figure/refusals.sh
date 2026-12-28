#!/usr/bin/env bash
# Shows that figure/check.sh refuses what it should: a name over another repository's mark, two names that meet,
# a name off the canvas, a month and a year that do not add up, a faint ink and a certificate with a claim left out.
# It first needs the true certificate to be accepted.
# Usage: figure/refusals.sh, with ANTT and ANTT_LIBRARY set as for figure/check.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
true_one=$(dirname "$here")/built/Built.antt
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

"$here/check.sh" > "$work/log" 2>&1 || { cat "$work/log" >&2; echo "figure/refusals.sh: the true certificate is refused" >&2; exit 1; }
echo "accepted: the certificate as built"

# refused WHAT SCRIPT: the certificate through that sed script. AnTT returns 1 for what it refuses.
refused() {
  local what=$1 status=0
  sed -E "$2" "$true_one" > "$work/Built.antt"
  ! cmp -s "$true_one" "$work/Built.antt" || { echo "figure/refusals.sh: nothing was changed: $what" >&2; exit 1; }
  "$here/check.sh" "$work/Built.antt" > "$work/log" 2>&1 || status=$?
  if [ "$status" != 1 ]; then
    cat "$work/log" >&2
    echo "figure/refusals.sh: exit $status, not 1: $what" >&2
    exit 1
  fi
  echo "refused, as it should be: $what"
}

# The first name is moved onto the mark of the repository after its own, or onto the second name.
own=$(grep -m1 -oE '^  name [0-9]+' "$true_one" | grep -oE '[0-9]+$')
other=$(awk '/^marks = \[/ { inside = 1; next } inside && /^\]/ { exit } inside { print }' "$true_one" \
  | sed -n "$((own + 2))p" | grep -oE 'box [0-9]+ [0-9]+ [0-9]+ [0-9]+')
second=$(grep -oE '^  name [0-9]+ \(box [0-9]+ [0-9]+ [0-9]+ [0-9]+\)' "$true_one" | sed -n 2p | grep -oE 'box [0-9 ]+')
refused "a name over another repository's mark" "0,/^  name ([0-9]+) \(box [0-9 ]+\)/s//  name \1 ($other)/"
refused "two names that meet" "0,/^  name ([0-9]+) \(box [0-9 ]+\)/s//  name \1 ($second)/"
refused "a name that leaves the canvas" "0,/^  name ([0-9]+) \(box [0-9]+ /s//  name \1 (box 8300 /"
refused "a month that does not add up" "s/^months = \[ ([0-9]+), ([0-9]+),/months = [ \2, \1,/"
refused "a year that does not add up" "s/^(pub year_adds_up : sum months ≡ )[0-9]+$/\11/"
refused "a faint text ink" "s/^text_inks = \[ [0-9]+,/text_inks = [ 4499,/"
refused "a faint mark" "s/^mark_inks = \[ [0-9]+,/mark_inks = [ 2999,/"
refused "a certificate with a claim left out" "/^pub names_apart /,/^names_apart = refl$/d"
