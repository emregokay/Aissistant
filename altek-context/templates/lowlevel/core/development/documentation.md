# Documentation

The documentation artifacts of {{PROJECT_NAME}}: Doxygen comments and the API reference, Architecture Decision
Records, `README.md`, `CHANGELOG.md`, and hardware notes (embedded) or runbooks (trading). NOT here: the
`ai-context/` sync duty ([development/ai-rules.md](development/ai-rules.md)), `docs/compliance/`
([standards/safety-standards-map.md](standards/safety-standards-map.md)), comment layout
([standards/coding-style.md](standards/coding-style.md)).

## 1. Catalog

| Artifact | Location | Updated |
|---|---|---|
| Doxygen comments | public headers under `libs/<component>/include/<pkg>/<component>/` | same PR as the declaration |
| API reference | `docs/Doxyfile` → `build/docs/` | docs lane on every PR; published from release tags |
| ADRs | `docs/adr/NNNN-<kebab-title>.md` | with the deciding change |
| `README.md`, `CHANGELOG.md` | repository root | same PR as the command or the user-visible change |
<!-- IF:lowlevel.profile=embedded -->
| Hardware notes | `docs/hw/<board>.md` | same PR as the board, pin or peripheral change |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Runbooks | `docs/runbooks/<procedure>.md` | same PR as the procedure, alert or command change |
<!-- /IF -->

HARD RULE: generated documentation — `build/docs/`, Doxygen XML, Sphinx HTML — is never committed.

## 2. Doxygen contract

| Declaration in a public header | Required commands |
|---|---|
| the header | `@file`, `@brief`, and the tier line `Allocation: <tier>` ([memory-and-ownership](standards/memory-and-ownership.md)) |
| function | `@brief`; `@param[in]`, `@param[out]` or `@param[in,out]` per parameter; `@return`, or one `@retval` per status value; `@pre` per precondition an assertion macro checks |
| type, enumerator, macro, constant | `@brief` |
| function reachable from more than one thread, task or ISR | `@par Thread safety` naming the allowed contexts |
| deprecated declaration | `@deprecated` naming the replacement and the removal version ([api-and-abi](standards/api-and-abi.md)) |

- One comment form per repository: `/** … */` blocks with `@` commands, never mixed with `///` or
  `\`-commands. `@return` and `@retval` name exact enumerators, never "an error".
<!-- IF:lowlevel.language=c -->
```c
/**
 * @brief Copies one byte into the ring; never blocks.
 * @param[in,out] r  handle from ring_init(); not NULL.
 * @param[in]     b  byte to store.
 * @retval RING_OK    stored.
 * @retval RING_FULL  ring full; nothing stored.
 */
APP_NODISCARD ring_status_t ring_push(ring_t* r, uint8_t b);
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
/**
 * @brief Decodes one length-prefixed frame from the front of @p in.
 * @param[in] in  received bytes; may end inside a frame.
 * @return the frame and the bytes consumed, or `ErrorCode::kFrameTruncated`, `ErrorCode::kFrameBadCrc`.
 * @pre   `in.size() <= kMaxFrameBytes`.
 */
[[nodiscard]] app::expected<Decoded, ErrorCode> decode_frame(std::span<const std::byte> in) noexcept;
```
<!-- /IF -->

```text
# docs/Doxyfile — keys fixed by this contract; doxygen runs from the repository root
INPUT                 = libs
RECURSIVE             = YES
FILE_PATTERNS         = *.h *.hpp
EXCLUDE_PATTERNS      = */libs/*/src/* */libs/*/tests/*   # matched against absolute paths
EXTRACT_ALL           = NO
WARN_IF_UNDOCUMENTED  = YES
WARN_NO_PARAMDOC      = YES
WARN_AS_ERROR         = YES
ALIASES               = sideeffect="@par Side effects:^^"   # standards/functional-style.md
OUTPUT_DIRECTORY      = build/docs
```

- Doxygen 1.18.0 (2026-08-13) is pinned in the CI image; the docs lane runs `doxygen docs/Doxyfile` with
  the build's `SOURCE_DATE_EPOCH` exported ([quality/ci-pipeline.md](quality/ci-pipeline.md)). C-only
  repositories add `OPTIMIZE_OUTPUT_FOR_C = YES`; a single-component library sets `INPUT = include`.
- A library other repositories link also builds a Sphinx site through Breathe (`GENERATE_XML = YES`; Sphinx
  ≥ 7.2, Doxygen ≥ 1.9.2) with `sphinx-build -W`; firmware, engines and tools ship the Doxygen HTML only.

HARD RULE: every declaration in a public header carries a Doxygen `@brief`; `EXTRACT_ALL = YES`,
`WARN_AS_ERROR = NO` or an `EXCLUDE` entry added to silence a warning is forbidden.

## 3. Architecture Decision Records

| Rule | Value |
|---|---|
| Path | `docs/adr/NNNN-<kebab-title>.md`; 4 digits without gaps; `0001-architecture.md` is the first ([architecture](architecture/architecture.md) §1) |
| Template | MADR 4.0.0 (2024-09-17): front matter `status`, `date`, `decision-makers`; headings `Context and Problem Statement`, `Decision Drivers`, `Considered Options`, `Decision Outcome` (with `Consequences` and `Confirmation`), `Pros and Cons of the Options`, `More Information` |
| Status | `proposed` · `accepted` · `rejected` · `deprecated` · `superseded by ADR-NNNN` |
| Scope | one decision per file; ≥ 2 considered options; `Confirmation` names the CI job or test that proves it; the rulebook doc whose rule it sets names the ADR number |

| An ADR lands with | Rule owner |
|---|---|
| a dialect pin, opt-in edition or compiler-major bump | [language-editions](standards/language-editions.md) |
| a new layer, edge or port | [architecture](architecture/architecture.md) |
| the build system, package manager, test framework or logging library | [cmake](build/cmake.md) · [dependencies](build/dependencies.md) · [testing](quality/testing.md) |
| the claimed coding standard; an exception policy other than the profile default | [safety-standards-map](standards/safety-standards-map.md) · [error-handling](standards/error-handling.md) |
<!-- IF:lowlevel.profile=embedded -->
| the RTOS or SDK, the crypto library | [platform-sdks](standards/platform-sdks.md) · [device-identity-and-crypto](security/device-identity-and-crypto.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| the latency class, the kernel-bypass tier | [latency-budget-and-measurement](standards/latency-budget-and-measurement.md) · [network-and-nic](operations/network-and-nic.md) |
<!-- /IF -->

HARD RULE: an `accepted` ADR is never edited except its status line; a changed decision is a new ADR that
names the one it supersedes.

## 4. README and CHANGELOG

| README section | Content |
|---|---|
| Title and toolchains | `# {{PROJECT_NAME}}`, `{{ONE_LINE_DESCRIPTION}}`; {{TOOLCHAIN}}, {{BUILD_SYSTEM}} and the dialect pin, each with its version |
| Build, test, layout | `cmake --workflow --preset dev` · `ctest --preset dev` · one link to `ai-context/PROJECT_MAP.md`, no second tree |
| Configuration | env var and config-key NAMES with their purpose — never values |
<!-- IF:lowlevel.profile=embedded -->
| Flash and debug | the `cross-<target>` preset and the flash command for {{TARGET_MCU}} |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Run | the engine command with its config path; the paper gateway first |
<!-- /IF -->

- Every README command is byte-identical to a CI step ([quality/ci-pipeline.md](quality/ci-pipeline.md)).
- `CHANGELOG.md` follows the Keep a Changelog layout: `## [Unreleased]` on top, then
  `## [x.y.z] - YYYY-MM-DD`; groups `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`.
- Versions follow SemVer 2.0.0; what makes a change MAJOR for API, ABI and SOVERSION is owned by
  [standards/api-and-abi.md](standards/api-and-abi.md); an entry forcing a MAJOR starts with `**BREAKING**`.
- Each line names its artifact — `ring_push()`, `RISK_PRICE_COLLAR`, a config key, a wire field.
<!-- IF:lowlevel.profile=embedded -->
- A `Security` entry names the CVE ID and the fixed firmware version; the release notes link the SBOM and
  VEX ([security/vulnerability-response.md](security/vulnerability-response.md)).
<!-- /IF -->

HARD RULE: a PR that changes a public header, wire format, configuration key or error code adds its
`[Unreleased]` line in the same PR; entries are never reconstructed from `git log` at release time.
<!-- IF:lowlevel.profile=embedded -->
## 5. Hardware notes

One `docs/hw/<board>.md` per board component
([architecture/firmware-architecture.md](architecture/firmware-architecture.md)):

| Section | Content |
|---|---|
| Parts | {{TARGET_MCU}} and every external device: silicon revision, reference manual and errata sheet, each with its document revision |
| Memory map | flash {{FLASH_KB}} KB and RAM {{RAM_KB}} KB regions — a link to the linker script, never a copy |
| Pins and clocks | pin → signal → peripheral instance → driver; clock sources and the frequency each driver assumes |
| Peripheral allocation | DMA channels, timers and IRQ lines per driver; IRQ priorities are owned by [rtos-and-isr-discipline](standards/rtos-and-isr-discipline.md) |
| Errata | erratum ID → workaround site `file:line` |

- Register facts — addresses, bit fields, reset values — are never retyped in Markdown; the vendor device
  header (CMSIS) or the devicetree is the source, and the note links it.
- A driver's `@file` block names its peripheral, the reference-manual chapter it implements and every
  erratum it works around; the workaround line carries `/* erratum <ID>: <effect> */`.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
## 5. Runbooks

One procedure per file, `docs/runbooks/<procedure>.md`, for every procedure of
[operations/trading-operations.md](operations/trading-operations.md) (start and end of day, deployment, venue
session loss) and [domain/pre-trade-risk.md](domain/pre-trade-risk.md) (kill switch, limit override).

- Front matter: `owner` (a role), `applies-to` (engine, venue {{EXCHANGE}} or component), `alerts` (the alert
  names that link here), `last-tested` (YYYY-MM-DD). Headings: `Trigger`, `Preconditions`, `Steps`,
  `Verification`, `Rollback`, `Escalation` — roles and the on-call rota, never personal phone numbers.
- Each step is an exact command or UI action with its expected result; configuration appears as env var and
  key NAMES only. Every alert rule names its runbook path; an alert without one fails review.
- Each drill that [standards/regulatory-map.md](standards/regulatory-map.md) requires (yearly
  business-continuity and kill-switch tests) updates `last-tested` and appends its result to the runbook.

HARD RULE: a kill-switch or business-continuity runbook whose `last-tested` date is more than 12 months old
blocks the next release.
<!-- /IF -->

## Anti-patterns

- `EXTRACT_ALL = YES`, `WARN_AS_ERROR = NO` in `docs/Doxyfile` — document the declaration or make it private.
- `/** @brief Gets the value. */` on `get_value()` — state units, range and calling context.
- `docs/adr/0007-*.md` edited after `status: accepted`; two decisions in one ADR; a gap in the numbering.
- `- misc fixes`, `- bump deps` in `CHANGELOG.md` — name the header, key, code or package.
<!-- IF:lowlevel.profile=embedded -->
- Register addresses or bit masks typed into Markdown — link the device header or the devicetree node.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- A runbook step "restart the gateway" without the command; a password or token inside a runbook.
<!-- /IF -->

## Sources

- Doxygen changelog (1.18.0) — https://www.doxygen.nl/manual/changelog.html
- Breathe — https://github.com/breathe-doc/breathe
- MADR 4.0 — https://adr.github.io/madr/ · releases — https://github.com/adr/madr/releases
- Semantic Versioning 2.0.0 — https://semver.org/
- Zephyr, Kconfig tips and best practices (hardware facts in devicetree) — https://docs.zephyrproject.org/latest/build/kconfig/tips.html
- Commission Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng

See also: [development/ai-rules.md](development/ai-rules.md) ·
[standards/api-and-abi.md](standards/api-and-abi.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[development/feature-checklist.md](development/feature-checklist.md)
