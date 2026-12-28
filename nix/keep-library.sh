# shellcheck shell=bash
# Sourced. keep_library APP OUTPUT: copies the steps of the library's crates out of ./work, and leaves APP's.
keep_library() {
  local app=$1 to=$2/work crate step start cuts i
  mkdir -p "$to/src"
  keep() {
    [ -e "work/$1" ] && [ -e "work/src/$1.antt" ] || return 0
    cp "work/$1" "$to/$1"
    cp "work/src/$1.antt" "$to/src/$1.antt"
    echo "pub mod $1" >> "$to/src/Lib.antt"
  }
  for crate in core global alloc bump os; do
    for step in work/src/*"_$crate.antt"; do
      step=$(basename "$step" .antt)
      if [[ $step =~ ^(Syntax[0-9]+|Part[0-9]+|Imported|Crate)_ ]]; then keep "$step"; fi
    done
  done
  # The library's batches of MIR end where APP's own items start.
  start=$(head -c 200 "work/Crate_$app" | sed -En '1s/^[^=]*= \[\]; count = ([0-9]+).*/\1/p')
  mapfile -t cuts < <(echo 0; grep -oE '[0-9]+' work/Ends)
  for ((i = 1; i < ${#cuts[@]}; i++)); do
    if ((cuts[i] <= start)); then keep "Mir${cuts[i - 1]}"; fi
  done
  cp -r cache "$2/cache"
  echo "kept $(wc -l < "$to/src/Lib.antt") steps of the library, up to item $start"
}
