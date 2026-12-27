#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
base=4546dfa0690b32574509b6e2c5e21b72c787e7ff
p0=5d1f32b0338b0c4c9e8bc35801cbf9a7b157566d
both=b43beb4e0236831deeb2458eba454328f47aae62
dest=packages/deltadown/bench/p0-tail
[[ $P2_SHA =~ ^[a-f0-9]{40}$ && $(git -C .p2-source rev-parse --verify HEAD) == "$P2_SHA" ]]
# Fail on reused scratch paths so an old bundle or sample cannot enter this run.
mkdir .lab "$dest/builds" "$dest/out"
printf '{"base":"%s","p0":"%s","p2":"%s","combined":"%s","same":"%s"}\n' \
  "$base" "$p0" "$P2_SHA" "$both" "$both" > "$dest/out/revisions.json"
for key in base p0 p2 combined; do
  repo=.
  case "$key" in
    base) rev=$base;;
    p0) rev=$p0;;
    p2) repo=.p2-source; rev=$P2_SHA;;
    combined) rev=$both;;
  esac
  dir=".lab/$key"
  mkdir "$dir"
  git -C "$repo" archive "$rev:packages/deltadown" src package.json tsconfig.json tsconfig.lib.json tsdown.config.ts | tar xf - -C "$dir"
  (cd "$dir" && ../../node_modules/.bin/tsdown)
  cp "$dir/dist/index.js" "$dest/builds/$key.js"
done
