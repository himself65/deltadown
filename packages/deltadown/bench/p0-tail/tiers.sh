#!/usr/bin/env bash
set -eo pipefail
node tiers.mjs
for tier in normal capped early;do
  opts=()
  case "$tier" in
    capped) opts=(--max-opt=2);;
    early) opts=(--invocation-count-for-turbofan=300);;
  esac
  for arm in base p0;do
    TRACING=1 node "${opts[@]}" --trace-opt --trace-deopt node-arm.mjs "$arm" > "trace-$arm.log"
    grep -E 'PHASE|projectTags|flatTags|tagContext|inlineTokens|JSFunction (spans|restore) ' "trace-$arm.log" > "out/trace-$tier-$arm.txt"
  done
done
