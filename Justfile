# Lists the recipes.
default:
    @just --list

# Builds the page. `result` links to it.
build:
    nix build --print-build-logs

# Runs every test. One of them fails when a committed file differs from the build.
check:
    nix flake check --print-build-logs

# Builds the page and puts it in place. Commit it with its source, signed.
write:
    #!/usr/bin/env bash
    set -euo pipefail
    page=$(nix build --no-link --print-out-paths --print-build-logs)
    find img -name '*.svg' -delete
    mkdir -p img/chips built
    install -m 644 -t . "$page/README.md" "$page/segments.json"
    install -m 644 -t img "$page"/img/*.svg
    install -m 644 -t img/chips "$page"/img/chips/*.svg
    install -m 644 -t built "$page/built/Built.antt"

# Tests the data against the pages it cites and writes the dates. Run `write` after it.
import:
    nix run .#import

# Compares what GitHub serves from main with the files here.
live:
    #!/usr/bin/env bash
    set -euo pipefail
    for file in README.md img/*.* img/chips/* built/*; do
      curl -fsS "https://raw.githubusercontent.com/Jesssullivan/Jesssullivan/main/$file" | cmp - "$file"
    done
    echo "main serves the page as it is here"

# Reads the public data again, builds and commits the snapshot and the built files alone. A timer runs it.
daily:
    nix run .#daily

# Writes the kit's lock after a change to kit/src.
kit-lock:
    tools/kit-lock.sh --write

# Fails when the data that main shows was read more than two days ago.
fresh:
    #!/usr/bin/env bash
    set -euo pipefail
    as_of=$(curl -fsS https://raw.githubusercontent.com/Jesssullivan/Jesssullivan/main/data/snapshot.json | jq -r .as_of)
    age=$(( ($(date -u +%s) - $(date -u -d "$as_of" +%s)) / 86400 ))
    [ "$age" -le 2 ] || { echo "main's data was read on $as_of, $age days ago" >&2; exit 1; }
    echo "main's data was read on $as_of"
