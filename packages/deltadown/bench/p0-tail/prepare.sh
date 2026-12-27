#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
base=4546dfa0690b32574509b6e2c5e21b72c787e7ff
p0=5d1f32b0338b0c4c9e8bc35801cbf9a7b157566d
both=b43beb4e0236831deeb2458eba454328f47aae62
dest=packages/deltadown/bench/p0-tail
mkdir -p "$dest/out" "$dest/builds"
for key in base p0 p1 combined;do
  rev=$base
  case "$key" in p0) rev=$p0;; combined) rev=$both;; esac
  dir=".lab/$key"
  mkdir -p "$dir"
  git archive "$rev:packages/deltadown" src package.json tsconfig.json tsconfig.lib.json tsdown.config.ts | tar xf - -C "$dir"
  if [[ $key == p1 ]]; then
    git diff "$p0" "$both" -- packages/deltadown/src | git apply -p3 --directory="$dir"
  fi
  (cd "$dir" && ../../node_modules/.bin/tsdown)
  cp "$dir/dist/index.js" "$dest/builds/$key.js"
done
