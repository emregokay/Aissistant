# Static Analysis

Analyzers, the `.clang-tidy` contract, lanes, the baseline gate and suppressions for {{PROJECT_NAME}}. NOT
here: the claimed coding standard and its compliance evidence
([standards/safety-standards-map.md](standards/safety-standards-map.md)), naming, size and include rules
([standards/coding-style.md](standards/coding-style.md)), compiler warnings
([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), job wiring
([quality/ci-pipeline.md](quality/ci-pipeline.md)).

## Lanes

| Lane | Tool (pinned) and mode | Scope | CI job |
|---|---|---|---|
| clang-tidy | clang-tidy 23 (LLVM 23.1.2, 2026-09-22) | TUs the PR changes; every TU on merge | `tidy` (pr), `analyzers` (merge) |
| Clang Static Analyzer | CodeChecker 6.29.1, cross-TU (`--ctu`) with Z3 refutation | every TU | `analyzers` (merge) |
| Cppcheck | Cppcheck 2.22.0 (2026-09-19), `--enable=warning,style,performance,portability --inline-suppr` | every TU of `compile_commands.json` | `analyzers` (merge) |
<!-- IF:lowlevel.language=c -->
| GCC analyzer | GCC 16.2 (2026-08-07) `-fanalyzer`, plus a `-fanalyzer-checker=taint` pass over parser TUs | C TUs — C++ support in GCC 16 is limited | `analyzers` (merge) |
<!-- /IF -->
<!-- IF:lowlevel.safety_standard=misra-c or lowlevel.safety_standard=misra-cpp -->
| Certified analyzer | the tool named in the GEP of [standards/safety-standards-map.md](standards/safety-standards-map.md) | the claimed guideline subset | `analyzers` (merge) and every release |
<!-- /IF -->

- Every lane reads the `compile_commands.json` its preset exports; tool versions are pinned in the CI image
  and match the local pre-commit hook (clang-tidy 23).
- Every merge to `main` runs `analyzers`, so each change meets at least one analyzer beyond the compiler
  (Power of 10 rule 10).
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
- Firmware is analyzed twice: the host preset (same sources with host-twin adapters) and the
  `cross-<target>` preset for target-only TUs (startup, vector table, BSP).
<!-- /IF -->
- An analyzer upgrade is its own PR that re-stores the baseline; each finding it adds is fixed or baselined
  with an owner in that PR.

## Gate: baseline diff and SARIF

- CodeChecker aggregates every lane; the baseline is the report set of the last green `main`.
- A PR fails on any report that `CodeChecker cmd diff --new` lists against the baseline.
- The baseline only shrinks: the merge job re-stores it from the new `main`; it grows only through the
  onboarding import of legacy code and through an analyzer-upgrade PR, both reviewed as such.
- Every lane writes SARIF — the GCC analyzer with `-fdiagnostics-format=sarif-file`, the others through
  CodeChecker — and CI publishes it ([quality/ci-pipeline.md](quality/ci-pipeline.md)).

HARD RULE: a PR that adds a report to any lane fails; only the merge job, an onboarding import or an
analyzer-upgrade PR writes the baseline.

HARD RULE: findings of severity `CRITICAL` or `HIGH` are fixed — never suppressed, never baselined after the
onboarding import.

## `.clang-tidy` contract

```yaml
# .clang-tidy (repository root) — full reference file: examples/tooling-configs.md
# Each "-<check>" below has a row (check, reason, owner) in docs/analysis/disabled-checks.md.
Checks: >-
  -*, bugprone-*, cert-*, clang-analyzer-*, concurrency-*, cppcoreguidelines-*, misc-*,
  modernize-*, performance-*, portability-*, readability-*,
  -modernize-use-trailing-return-type
WarningsAsErrors: >-
  bugprone-*, cert-*, clang-analyzer-*, concurrency-*, cppcoreguidelines-*, misc-include-cleaner
HeaderFilterRegex: '.*/(include|src|libs|tests)/.*'
ExcludeHeaderFilterRegex: '.*/(external|build)/.*'
CheckOptions:  # plus the naming and function-size values of standards/coding-style.md
  cppcoreguidelines-macro-usage.AllowedRegexp: '^APP_'   # the project macros of coding-style §7
  cppcoreguidelines-avoid-do-while.IgnoreMacros: true     # do { … } while (0) macro bodies
```

- Only the root file enables checks and promotes errors. A nested `.clang-tidy` sets
  `InheritParentConfig: true` and changes only `CheckOptions` (the C naming column of
  [standards/coding-style.md](standards/coding-style.md)) or, under `tests/` and `libs/*/tests/`, disables checks
  that have a `disabled-checks.md` row.
- Never disabled, not even nested: `bugprone-use-after-move`, `bugprone-unchecked-optional-access`,
  `bugprone-dangling-handle`, `cppcoreguidelines-pro-bounds-*`, `cppcoreguidelines-pro-type-*`,
  `cppcoreguidelines-owning-memory`, `cppcoreguidelines-no-malloc`, `cert-err33-c`, `cert-err34-c`,
  `concurrency-mt-unsafe`, `misc-const-correctness`; a site that must break one carries a named suppression.
- A command-line `--warnings-as-errors` is appended to the file's value, so CI passes neither it nor
  `--checks` ([quality/ci-pipeline.md](quality/ci-pipeline.md)).
- A check is added or removed only in a PR that changes `.clang-tidy` and `disabled-checks.md` together.
- Project macros pass `cppcoreguidelines-macro-usage` through `AllowedRegexp`, never per-definition `NOLINT`s;
  where `cppcoreguidelines-virtual-class-destructor` reports a `final` adapter of a port whose destructor is
  protected and non-virtual (C.35), the class head carries a named `NOLINT` citing C.35.

HARD RULE: `Checks: '*'` and `WarningsAsErrors: '*'` are forbidden — the first enables every module's
house-style checks, the second turns each check a clang-tidy upgrade adds into a build break; both lists
stay enumerated.

## Suppressions

| Tool | Form | Limit |
|---|---|---|
| clang-tidy, one line | `// NOLINT(<check>): <why>` or `// NOLINTNEXTLINE(<check>): <why>` | named checks only |
| clang-tidy, block | `// NOLINTBEGIN(<check>): <why>` … `// NOLINTEND(<check>)` | ≤ 20 lines |
| Clang analyzer, Cppcheck, GCC, certified tool | the tool's inline suppression with the check id and a `why:` on the same line | a row in `docs/analysis/suppressions.md`: id, file, owner, reason, expiry ≤ 180 days |
| claimed MISRA guideline | the above plus `DEV-<nnn>` | §4 of [standards/safety-standards-map.md](standards/safety-standards-map.md) |

- The nightly job fails on a `suppressions.md` row past its expiry date.

- The one standing exception to `cppcoreguidelines-pro-bounds-constant-array-index`: a power-of-two ring indexed
  with `i & kMask` (capacity checked by `static_assert(std::has_single_bit(kCapacity))`) carries
  `// NOLINT(cppcoreguidelines-pro-bounds-constant-array-index): masked index` on that line.
HARD RULE: every suppression names its check and states why; a bare `NOLINT`, `NOLINTNEXTLINE` or
`NOLINTBEGIN` fails review, and a `NOLINTBEGIN` block spans at most 20 lines.

## Anti-patterns

- `// NOLINT` at line end, `// NOLINT //`, `NOLINTNEXTLINE` without `(` — name the check and the reason.
- `NOLINTBEGIN` blocks over 20 lines — fix the code or narrow the block.
- `Checks: '*'`, `WarningsAsErrors: '*'`; `--warnings-as-errors=` or `--checks=` in a CI script — the root
  `.clang-tidy`.
- A `.clang-tidy` below the root without `InheritParentConfig: true` — inherit, then change options only.
- `|| true` or `continue-on-error: true` on an analyzer step — the lane gates.
- A PR diff that adds entries to the baseline — fix the finding, or suppress it at the site with a reason.
- A `HIGH` finding in `suppressions.md` — fix it.

## Sources

- Clang-Tidy (`WarningsAsErrors`, `HeaderFilterRegex`, `NOLINT`) — https://clang.llvm.org/extra/clang-tidy/ · checks list — https://clang.llvm.org/extra/clang-tidy/checks/list.html
- CodeChecker (Ericsson) — https://github.com/Ericsson/codechecker
- Cppcheck — https://cppcheck.sourceforge.io/ · releases — https://github.com/danmar/cppcheck/releases
- GCC, Static Analyzer Options — https://gcc.gnu.org/onlinedocs/gcc/Static-Analyzer-Options.html · GCC 15 changes (SARIF output) — https://gcc.gnu.org/gcc-15/changes.html
- Holzmann, The Power of Ten (rule 10) — https://spinroot.com/gerard/pdf/P10.pdf
- Interpretica, Static Analysis Tools for Embedded C and C++ (2026) — https://interpretica.io/research/static-analysis-tools-embedded-cpp-2026/

See also: [standards/safety-standards-map.md](standards/safety-standards-map.md) ·
[standards/coding-style.md](standards/coding-style.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[examples/tooling-configs.md](examples/tooling-configs.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)
