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
    install -m 644 -t . "$page/README.md" "$page/segments.json"
    install -m 644 -t img "$page"/img/*.svg

# Tests the data against the pages it cites and writes the dates. Run `write` after it.
import:
    nix run .#import

# Compares what GitHub serves from main with the files here.
live:
    #!/usr/bin/env bash
    set -euo pipefail
    for file in README.md img/*; do
      curl -fsS "https://raw.githubusercontent.com/Jesssullivan/Jesssullivan/main/$file" | cmp - "$file"
    done
    echo "main serves the page as it is here"
