#!/usr/bin/env bash
# Compiles the program's logic with rustc, which checks its borrows and stops on an overflow. Rattle's first
# compiler checks neither. Usage: tools/twin.sh OUTPUT, with rustc on PATH. The twin reads and writes as the
# program does, so the two can be compared byte for byte. It also tests the day numbers on known dates.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
output=$(realpath -m "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Takes out what only Rattle has: the targets, the totality mark, the clauses, `unconfined`, the `Drop` that a
# linear type derives, and the allocator.
plain() {
  sed -E -e '/^#!\[(targets|total)/d' -e '/^ *(requires|ensures)( [a-z_]+)? \{.*\}$/d' \
    -e '/^ *#\[unconfined\]$/d' -e '/^ *#\[derive\(Drop\)\]$/d' \
    -e '/^use bump::PerThread;$/d' -e '/^#\[global_allocator\]$/d' -e '/^static HEAP: PerThread = PerThread;$/d' "$1"
}

mkdir -p "$work/page" "$work/kit" "$work/main"
{ plain "$here/page/src/lib.rt"; echo 'extern crate alloc;'; } > "$work/page/lib.rs"
for file in "$here"/kit/src/*.rt; do
  plain "$file" > "$work/kit/$(basename "${file%.rt}").rs"
done
echo 'extern crate alloc;' >> "$work/kit/lib.rs"
for file in "$here"/src/*.rt; do
  plain "$file" > "$work/main/$(basename "${file%.rt}").rs"
done
sed -i -e 's/^fn main() -> u8 {$/fn rattle_main() -> u8 {/' "$work/main/main.rs"
cat >> "$work/main/main.rs" <<'END'
extern crate alloc;

/// Stands in for the `os` crate, whose system calls only Rattle can declare.
mod os {
    pub fn read_file(path: &[u8]) -> Option<Vec<u8>> {
        std::fs::read(std::str::from_utf8(&path[..path.len() - 1]).ok()?).ok()
    }

    pub fn write_file(path: &[u8], bytes: &[u8]) -> bool {
        match std::str::from_utf8(&path[..path.len() - 1]) {
            Ok(path) => std::fs::write(path, bytes).is_ok(),
            Err(_) => false,
        }
    }
}

fn main() {
    std::process::exit(rattle_main() as i32)
}
END
flags=(--edition 2024 -C overflow-checks=on -C debug-assertions=on -D warnings -A dead_code)
rustc "${flags[@]}" --crate-type rlib --crate-name page -o "$work/libpage.rlib" "$work/page/lib.rs"
rustc "${flags[@]}" --crate-type rlib --crate-name kit -o "$work/libkit.rlib" "$work/kit/lib.rs"
rustc "${flags[@]}" --crate-name profile --extern page="$work/libpage.rlib" --extern kit="$work/libkit.rlib" \
  -o "$output" "$work/main/main.rs"

mkdir "$work/dates"
cat > "$work/dates/main.rs" <<'END'
use kit::dates;

fn main() {
    let days = [("2017-01-01", Some(0)), ("2020-02-29", Some(1154)), ("2020-08-02", Some(1309)),
        ("2026-09-25", Some(3554)), ("2027-04-01", Some(3742)), ("2028-01-01", Some(4017)), ("2016-12-31", None),
        ("2026-02-29", None), ("2026-13-01", None), ("2026-1-01", None)];
    for (date, day) in days {
        assert_eq!(dates::day_of(date.as_bytes()), day, "{date}");
        if let Some(day) = day {
            let mut back = Vec::new();
            dates::push_iso(&mut back, &dates::date_of(day));
            assert_eq!(back.as_slice(), date.as_bytes(), "{date}");
        }
    }
    // January 1, 2017 was a Sunday, and December 28, 2026 a Monday.
    assert_eq!(dates::weekday(0), 0);
    assert_eq!(dates::weekday(3648), 1);
}
END
rustc "${flags[@]}" --crate-name dates --extern kit="$work/libkit.rlib" -o "$work/dates/test" "$work/dates/main.rs"
"$work/dates/test"
echo "the day numbers of known dates hold"
