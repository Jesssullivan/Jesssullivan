# Sourced. compile NAME ROOT [CRATE=ROOT]...: compiles a Rattle program to ./program, with AnTT alone.
# It runs Rattle's own reference/stage0/stage0.sh, unchanged. No contract is proved and no borrow is checked.
# The variables: ANTT is the program, tree is Rattle's source and os is the crate that reads and writes files.
# Steps that are already in ./work are used again.
# shellcheck shell=bash disable=SC2154
compile() {
  local name=$1 root=$2 crate library=$PWD/rattle-tree/rattle/library
  shift 2
  cp -r "$tree" rattle-tree
  chmod -R u+w rattle-tree
  {
    echo "core $library/core/src/lib.rt"
    echo "global $library/global/src/lib.rt"
    echo "alloc $library/alloc/src/lib.rt global"
    echo "bump $library/bump/src/lib.rt"
    echo "os $os global alloc"
    for crate; do echo "${crate%%=*} ${crate#*=} global alloc"; done
    echo "$name $root global alloc bump os $(for crate; do echo -n "${crate%%=*} "; done)"
  } > crates
  export ANTT HOME=$PWD ANTT_CACHE_DIR=$PWD/cache WORK=$PWD/work
  # The jobs are a constant, so that the output cannot depend on the host's count of cores.
  export JOBS=6 JOB_MEMORY=1
  mkdir -p "$ANTT_CACHE_DIR"
  env -C rattle-tree/rattle reference/stage0/stage0.sh --unproved "$PWD/crates" "$PWD/program"
}
