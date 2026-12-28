#!/usr/bin/env bash
# Has AnTT check the day's certificate, built/Built.antt, against the laws in figure/src/Layout.antt.
# Usage: figure/check.sh [CERTIFICATE], with ANTT naming the proof assistant and ANTT_LIBRARY its library.
# Trusted: this script, Bash and AnTT. The certificate holds the boxes and numbers as the program states them.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
certificate=$(realpath "${1:-$(dirname "$here")/built/Built.antt}")
antt=${ANTT:?name the antt executable}
library=${ANTT_LIBRARY:?name the folder antt/lib of the Rattle source}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir "$work/src"
mounts="\"native\": \"$library/native\", \"std\": \"$library\""
echo "{ \"name\": \"Figure\", \"mounts\": { $mounts }, \"native-extensions\": [\"nat\", \"char\", \"string\"] }" \
  > "$work/antt-project.json"
printf 'pub mod Layout\npub mod Built\n' > "$work/src/Lib.antt"
cp "$here/src/Layout.antt" "$work/src/Layout.antt"
cp "$certificate" "$work/src/Built.antt"
# Each claim must be in the certificate, so that an empty one is not accepted.
for claim in marks_fit names_fit names_apart names_clear_of_marks months_add_up year_adds_up text_inks_clear \
  mark_inks_clear; do
  grep -qx "$claim = refl" "$work/src/Built.antt" || { echo "figure/check.sh: the certificate lacks $claim" >&2; exit 1; }
done
(cd "$work" && HOME=$work "$antt" check --no-cache "$work/src")
echo "figure/check.sh: accepted"
