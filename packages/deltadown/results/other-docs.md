# Package documentation beyond READMEs

[Method and selection](../bench/other-docs.md) · [Raw data and digests](other-docs.json) · [Driver](../bench/unseen.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · P6 33aed7c · VectoJS 571430d. The candidate passed all 5995 prefixes, including links, close and retained snapshots.

Triples show **candidate / P6 / VectoJS**. Wall and CPU are median milliseconds per stream. Write p95 is in microseconds. Recovery counts show reference recoveries for our builds and degraded writes for VectoJS. Ratios are median paired control/candidate wall times. Above 1× favors the candidate. Parentheses count faster rounds out of 12. A dash means parity failed for that comparison.

## Target 16 UTF-16 units · seed 79101

- Against P6, 11/14 faster paired wall medians. The candidate tied or lost on wall time for tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, jsonc-parser/SECURITY.md. The candidate tied or lost on write p95 for playwright/lib/agents/playwright-test-coverage.prompt.md, tsdown/skills/tsdown/SKILL.md, jsonc-parser/SECURITY.md.
- Against VectoJS, 13/14 faster paired wall medians. The candidate tied or lost on wall time for marked/man/marked.1.md. The candidate tied or lost on write p95 for tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, jsonc-parser/CHANGELOG.md, @manypkg/find-root/CHANGELOG.md, @manypkg/get-packages/CHANGELOG.md.

| Package | Writes | Recoveries | Wall ms | CPU ms | p95 µs | vs P6 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| playwright/lib/agents/playwright-test-coverage.prompt.md 1.66.1 | 81 | 0 / 0 / 0 | 0.858 / 0.692 / 1.092 | 0.568 / 0.579 / 0.750 | 58.459 / 42.042 / 63.000 | 1.004× (6) | 1.580× (11) |
| tsdown/skills/tsdown/SKILL.md 0.23.13 | 81 | 0 / 0 / 0 | 0.960 / 0.876 / 1.034 | 0.659 / 0.526 / 0.635 | 56.209 / 51.042 / 52.542 | 0.863× (5) | 1.049× (7) |
| marked/man/marked.1.md 18.1.2 | 124 | 0 / 0 / 0 | 7.092 / 6.821 / 6.234 | 4.059 / 3.966 / 3.471 | 185.375 / 193.000 / 171.875 | 0.984× (5) | 0.887× (3) |
| typescript/SECURITY.md 6.0.3 | 160 | 0 / 0 / 0 | 0.658 / 0.712 / 0.959 | 0.617 / 0.659 / 0.966 | 12.792 / 13.500 / 17.583 | 1.060× (8) | 1.654× (12) |
| jsonc-parser/SECURITY.md 3.3.1 | 172 | 0 / 0 / 0 | 0.575 / 0.547 / 0.903 | 0.774 / 0.555 / 1.090 | 10.916 / 10.584 / 15.375 | 0.978× (5) | 1.636× (11) |
| jsonc-parser/CHANGELOG.md 3.3.1 | 179 | 0 / 0 / 0 | 1.069 / 17.098 / 1.271 | 1.071 / 15.634 / 1.268 | 30.292 / 428.333 / 15.584 | 12.585× (12) | 1.173× (9) |
| playwright/lib/agents/playwright-test-generator.agent.md 1.66.1 | 207 | 0 / 0 / 0 | 3.428 / 4.450 / 9.516 | 3.768 / 4.415 / 8.049 | 112.875 / 153.542 / 225.167 | 1.317× (9) | 2.085× (11) |
| @manypkg/tools/CHANGELOG.md 2.1.2 | 283 | 0 / 0 / 0 | 1.755 / 3.977 / 3.592 | 1.817 / 3.934 / 3.701 | 11.542 / 44.958 / 45.417 | 2.164× (12) | 1.999× (12) |
| playwright-core/lib/tools/skills/playwright-component-testing/references/gallery-spec.md 1.66.1 | 385 | 0 / 0 / 0 | 1.581 / 1.712 / 2.144 | 1.579 / 1.708 / 2.143 | 12.584 / 17.375 / 16.916 | 1.106× (11) | 1.384× (11) |
| @manypkg/find-root/CHANGELOG.md 3.1.0 | 432 | 0 / 408 / 0 | 3.748 / 46.076 / 4.238 | 3.747 / 47.165 / 4.240 | 30.875 / 205.500 / 24.167 | 12.425× (12) | 1.171× (12) |
| get-tsconfig/skills/get-tsconfig/SKILL.md 5.0.0-beta.7 | 432 | 0 / 0 / 0 | 1.022 / 1.026 / 1.785 | 1.063 / 1.027 / 1.786 | 8.041 / 10.291 / 13.708 | 1.012× (7) | 1.759× (12) |
| get-tsconfig/skills/get-tsconfig/MIGRATION.md 5.0.0-beta.7 | 547 | 0 / 0 / 0 | 1.825 / 2.620 / 4.246 | 1.831 / 2.674 / 4.247 | 10.541 / 19.666 / 25.250 | 1.447× (12) | 2.360× (12) |
| @manypkg/get-packages/CHANGELOG.md 3.1.0 | 551 | 0 / 527 / 0 | 6.139 / 94.904 / 6.470 | 5.890 / 91.874 / 6.332 | 35.000 / 347.375 / 30.250 | 15.364× (12) | 1.057× (9) |
| playwright-core/lib/tools/skills/playwright-cli/SKILL.md 1.66.1 | 1046 | 0 / 0 / 0 | 1.230 / 3.092 / 3.587 | 1.228 / 3.126 / 3.586 | 6.375 / 13.834 / 13.208 | 2.536× (12) | 2.888× (12) |

## Target 80 UTF-16 units · seed 79102

- Against P6, 8/14 faster paired wall medians. The candidate tied or lost on wall time for playwright/lib/agents/playwright-test-coverage.prompt.md, tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, typescript/SECURITY.md, jsonc-parser/SECURITY.md, get-tsconfig/skills/get-tsconfig/SKILL.md. The candidate tied or lost on write p95 for tsdown/skills/tsdown/SKILL.md, typescript/SECURITY.md, jsonc-parser/SECURITY.md.
- Against VectoJS, 13/14 faster paired wall medians. The candidate tied or lost on wall time for marked/man/marked.1.md. The candidate tied or lost on write p95 for tsdown/skills/tsdown/SKILL.md, @manypkg/find-root/CHANGELOG.md, @manypkg/get-packages/CHANGELOG.md.

| Package | Writes | Recoveries | Wall ms | CPU ms | p95 µs | vs P6 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| playwright/lib/agents/playwright-test-coverage.prompt.md 1.66.1 | 17 | 0 / 0 / 0 | 0.055 / 0.055 / 0.095 | 0.056 / 0.056 / 0.096 | 11.458 / 11.500 / 11.792 | 0.995× (4) | 1.728× (12) |
| tsdown/skills/tsdown/SKILL.md 0.23.13 | 17 | 0 / 0 / 0 | 0.058 / 0.059 / 0.073 | 0.059 / 0.059 / 0.073 | 8.041 / 6.500 / 6.958 | 0.982× (2) | 1.228× (10) |
| marked/man/marked.1.md 18.1.2 | 25 | 0 / 0 / 0 | 0.408 / 0.399 / 0.397 | 0.408 / 0.400 / 0.398 | 52.042 / 52.500 / 53.625 | 0.976× (4) | 0.991× (5) |
| typescript/SECURITY.md 6.0.3 | 31 | 0 / 0 / 0 | 0.146 / 0.143 / 0.235 | 0.146 / 0.143 / 0.235 | 12.417 / 12.000 / 18.250 | 0.991× (3) | 1.610× (12) |
| jsonc-parser/SECURITY.md 3.3.1 | 34 | 0 / 0 / 0 | 0.155 / 0.159 / 0.226 | 0.155 / 0.160 / 0.230 | 13.459 / 12.750 / 16.584 | 0.998× (6) | 1.485× (12) |
| jsonc-parser/CHANGELOG.md 3.3.1 | 36 | 0 / 0 / 0 | 0.310 / 3.191 / 0.404 | 0.310 / 3.077 / 0.399 | 15.583 / 186.208 / 18.333 | 9.981× (12) | 1.309× (10) |
| playwright/lib/agents/playwright-test-generator.agent.md 1.66.1 | 41 | 0 / 0 / 0 | 0.794 / 0.958 / 1.385 | 0.798 / 0.980 / 1.386 | 56.209 / 56.959 / 57.542 | 1.150× (10) | 1.763× (12) |
| @manypkg/tools/CHANGELOG.md 2.1.2 | 56 | 0 / 0 / 0 | 0.442 / 0.718 / 0.764 | 0.442 / 0.719 / 0.764 | 14.375 / 32.500 / 34.750 | 1.617× (12) | 1.726× (12) |
| playwright-core/lib/tools/skills/playwright-component-testing/references/gallery-spec.md 1.66.1 | 77 | 0 / 0 / 0 | 0.424 / 0.450 / 0.564 | 0.424 / 0.451 / 0.565 | 14.500 / 17.500 / 19.541 | 1.060× (10) | 1.326× (12) |
| @manypkg/find-root/CHANGELOG.md 3.1.0 | 88 | 0 / 83 / 0 | 0.907 / 10.336 / 1.013 | 0.908 / 10.473 / 1.013 | 32.667 / 212.666 / 25.375 | 11.254× (12) | 1.135× (11) |
| get-tsconfig/skills/get-tsconfig/SKILL.md 5.0.0-beta.7 | 88 | 0 / 0 / 0 | 0.360 / 0.353 / 0.538 | 0.361 / 0.353 / 0.538 | 13.208 / 14.166 / 16.083 | 0.999× (5) | 1.499× (12) |
| get-tsconfig/skills/get-tsconfig/MIGRATION.md 5.0.0-beta.7 | 112 | 0 / 0 / 0 | 0.576 / 0.765 / 1.141 | 0.577 / 0.765 / 1.141 | 13.500 / 24.166 / 28.375 | 1.314× (12) | 1.970× (12) |
| @manypkg/get-packages/CHANGELOG.md 3.1.0 | 113 | 0 / 108 / 0 | 1.339 / 17.265 / 1.357 | 1.341 / 17.621 / 1.355 | 31.042 / 297.250 / 28.667 | 12.898× (12) | 1.030× (9) |
| playwright-core/lib/tools/skills/playwright-cli/SKILL.md 1.66.1 | 205 | 0 / 0 / 0 | 0.338 / 0.630 / 0.828 | 0.339 / 0.631 / 0.827 | 7.875 / 15.000 / 13.625 | 1.878× (12) | 2.443× (12) |

## Target 192 UTF-16 units · seed 79103

- Against P6, 9/14 faster paired wall medians. The candidate tied or lost on wall time for playwright/lib/agents/playwright-test-coverage.prompt.md, tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, typescript/SECURITY.md, jsonc-parser/SECURITY.md. The candidate tied or lost on write p95 for playwright/lib/agents/playwright-test-coverage.prompt.md, tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, jsonc-parser/SECURITY.md, playwright/lib/agents/playwright-test-generator.agent.md.
- Against VectoJS, 13/14 faster paired wall medians. The candidate tied or lost on wall time for marked/man/marked.1.md. The candidate tied or lost on write p95 for playwright/lib/agents/playwright-test-coverage.prompt.md, tsdown/skills/tsdown/SKILL.md, marked/man/marked.1.md, jsonc-parser/CHANGELOG.md, playwright/lib/agents/playwright-test-generator.agent.md, @manypkg/find-root/CHANGELOG.md, get-tsconfig/skills/get-tsconfig/SKILL.md, @manypkg/get-packages/CHANGELOG.md.

| Package | Writes | Recoveries | Wall ms | CPU ms | p95 µs | vs P6 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| playwright/lib/agents/playwright-test-coverage.prompt.md 1.66.1 | 6 | 0 / 0 / 0 | 0.042 / 0.041 / 0.050 | 0.042 / 0.042 / 0.051 | 14.167 / 13.875 / 11.875 | 0.975× (2) | 1.191× (12) |
| tsdown/skills/tsdown/SKILL.md 0.23.13 | 6 | 0 / 0 / 0 | 0.036 / 0.035 / 0.042 | 0.036 / 0.036 / 0.043 | 13.375 / 9.542 / 9.958 | 0.989× (1) | 1.175× (11) |
| marked/man/marked.1.md 18.1.2 | 10 | 0 / 0 / 0 | 0.216 / 0.212 / 0.213 | 0.216 / 0.213 / 0.214 | 50.875 / 49.167 / 50.500 | 0.968× (1) | 0.986× (4) |
| typescript/SECURITY.md 6.0.3 | 13 | 0 / 0 / 0 | 0.082 / 0.080 / 0.127 | 0.082 / 0.081 / 0.128 | 14.917 / 15.084 / 25.042 | 0.988× (1) | 1.571× (12) |
| jsonc-parser/SECURITY.md 3.3.1 | 14 | 0 / 0 / 0 | 0.094 / 0.092 / 0.126 | 0.095 / 0.092 / 0.127 | 15.584 / 15.042 / 20.291 | 0.988× (2) | 1.333× (12) |
| jsonc-parser/CHANGELOG.md 3.3.1 | 15 | 0 / 0 / 0 | 0.181 / 1.260 / 0.220 | 0.182 / 1.234 / 0.222 | 25.083 / 180.959 / 24.375 | 6.696× (12) | 1.201× (12) |
| playwright/lib/agents/playwright-test-generator.agent.md 1.66.1 | 17 | 0 / 0 / 0 | 0.437 / 0.466 / 0.651 | 0.438 / 0.467 / 0.652 | 64.417 / 62.583 / 58.042 | 1.074× (10) | 1.481× (12) |
| @manypkg/tools/CHANGELOG.md 2.1.2 | 23 | 0 / 0 / 0 | 0.271 / 0.391 / 0.400 | 0.271 / 0.392 / 0.400 | 19.083 / 38.125 / 36.916 | 1.458× (12) | 1.480× (12) |
| playwright-core/lib/tools/skills/playwright-component-testing/references/gallery-spec.md 1.66.1 | 31 | 0 / 0 / 0 | 0.285 / 0.305 / 0.334 | 0.285 / 0.306 / 0.335 | 21.333 / 24.334 / 24.833 | 1.076× (12) | 1.184× (11) |
| @manypkg/find-root/CHANGELOG.md 3.1.0 | 34 | 0 / 32 / 0 | 0.546 / 3.796 / 0.550 | 0.546 / 3.797 / 0.551 | 39.167 / 208.458 / 32.541 | 6.942× (12) | 1.009× (8) |
| get-tsconfig/skills/get-tsconfig/SKILL.md 5.0.0-beta.7 | 34 | 0 / 0 / 0 | 0.247 / 0.250 / 0.307 | 0.247 / 0.251 / 0.307 | 27.708 / 27.750 / 24.583 | 1.003× (6) | 1.242× (12) |
| get-tsconfig/skills/get-tsconfig/MIGRATION.md 5.0.0-beta.7 | 43 | 0 / 0 / 0 | 0.395 / 0.457 / 0.604 | 0.396 / 0.458 / 0.605 | 24.083 / 32.750 / 34.917 | 1.171× (11) | 1.525× (12) |
| @manypkg/get-packages/CHANGELOG.md 3.1.0 | 44 | 0 / 42 / 0 | 0.710 / 6.548 / 0.748 | 0.710 / 6.559 / 0.749 | 34.833 / 269.917 / 33.584 | 9.131× (12) | 1.055× (11) |
| playwright-core/lib/tools/skills/playwright-cli/SKILL.md 1.66.1 | 85 | 0 / 1 / 0 | 0.225 / 0.413 / 0.473 | 0.225 / 0.413 / 0.473 | 11.000 / 27.709 / 22.292 | 1.847× (12) | 2.107× (12) |
