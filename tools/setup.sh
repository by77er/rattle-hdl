#!/bin/bash
# Gets what the library is built with, for x86-64 Linux: Rattle at one commit, at ../ext/rattle, with a ready compiler.
#
#   tools/setup.sh          the checkout and the compiler, for `bazel build //...`
#   tools/setup.sh --antt   also AnTT, built with Cargo (some minutes), for tools/glance
set -euo pipefail
commit=3237c1496bb7566637d2bacf51c67d8c984d4e56
sum=f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0
cd "$(dirname "$0")/.."
ext=$(realpath -m ../ext)
if [ ! -d "$ext/rattle/.git" ]; then
  mkdir -p "$ext/rattle"
  git -C "$ext/rattle" init -q
  git -C "$ext/rattle" remote add origin https://github.com/anthropics/rattle
fi
if [ "$(git -C "$ext/rattle" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
  git -C "$ext/rattle" fetch -q --depth 1 origin "$commit"
  git -C "$ext/rattle" checkout -q "$commit"
fi
compiler=$ext/rattle/rattle/build/rattle
if [ ! -x "$compiler" ]; then
  # An unofficial build of that commit. To build it instead, run ../ext/rattle/rattle/bootstrap.sh, which takes hours.
  mkdir -p "$(dirname "$compiler")"
  curl -fsSLo "$compiler.part" "https://rattle.bitcru.sh/builds/$commit/rattle"
  echo "$sum  $compiler.part" | sha256sum -c --quiet
  chmod +x "$compiler.part"
  mv "$compiler.part" "$compiler"
fi
if [ "${1:-}" = --antt ]; then
  (cd "$ext/rattle/antt" && cargo build --release --locked -p antt -p antt-core)
  ln -sfn "$ext/rattle/antt" antt
fi
echo "ready: bazel build //..."
