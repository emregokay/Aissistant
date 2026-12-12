# Safety and Coding Standards Map

Which coding standard this repo claims, how the claim is evidenced, how a deviation is approved and which
guidelines a tool can check. It does NOT restate the rules — they live in their topic docs — and analyzer
configuration and CI lanes live in [quality/static-analysis.md](quality/static-analysis.md).

## 1. Catalog (status 2026-09)

| Standard | Edition | Language target | Size | Status | Kit role |
|---|---|---|---|---|---|
| MISRA C:2025 | March 2025 | C90 / C99 / C11 / C18 — no C23 | 223 guidelines (LDRA; Perforce counts 225) | current; Rule 15.5 disapplied; new Rules 8.18, 8.19, 11.11, 19.3 | primary for safety-related or contractual C |
| MISRA C++:2023 | October 2023 | C++17 | 179 (4 directives + 175 rules) | current; replaces MISRA C++:2008 and AUTOSAR C++14 | primary for safety-related C++ |
| AUTOSAR C++14 | R19-03 / R22-11 | C++14 | ~400 rules | no longer current | legacy only — migrate (§2) |
| SEI CERT C | 2016 edition (site 2025) | C11 | 16 rule sections | maintained | security rules through `cert-*` checks |
| SEI CERT C++ | 2016 edition | C++14 | 11 rule sections | self-described "work in progress" | check source only |
| C++ Core Guidelines + GSL | living (2026-06-14); GSL 5.0.1 (2026-09-24) | C++17 and later | ~600 rules | current | default modern-C++ baseline |
| NASA/JPL Power of 10 | 2006 | C | 10 rules | stable | mandatory subset for MCU firmware |
| JSF AV C++ | December 2005 | C++03 | ~220 rules | historical | reference only |
| HIC++ | 4.0, October 2013 | C++11 | ~150 rules (unverified) | historical | reference only |

## 2. Selection

| `lowlevel.safety_standard` | Primary standard (the claim) | Enforced alongside | Typical repo |
|---|---|---|---|
| `misra-c` | MISRA C:2025, declared subset | CERT C via `cert-*`; Power of 10 on MCU targets | safety-related or contractual C firmware |
| `misra-cpp` | MISRA C++:2023, declared subset | Core Guidelines as design guidance; Power of 10 on MCU targets | safety-related C++ |
| `cert` | SEI CERT C / C++ rule list — checked, never "compliant" | Power of 10 on MCU targets | security-driven C without a MISRA contract |
| `core-guidelines` | C++ Core Guidelines + GSL | CERT C++ via `cert-*` | trading engines, edge-Linux services, tools |
| `none` | no claim; kit default checks: Core Guidelines (C++), CERT C (C) | Power of 10 on MCU targets | prototypes |

- [PROJECT_MAP.md](PROJECT_MAP.md) and the pin table of
  [standards/language-editions.md](standards/language-editions.md) name the primary standard, its edition
  and subset size; `docs/compliance/coding-standard.md` lists every adopted guideline ID (Zephyr declares
  147 MISRA C:2012 rules plus 5 project rules this way). An unlisted guideline is not claimed.
- `lowlevel.language=mixed` names one primary standard per language (MISRA C:2025 + MISRA C++:2023, or
  CERT C + Core Guidelines).
- A MISRA claim pins the dialect the standard covers: C17 for MISRA C:2025 (it stops at C18), C++17 for
  MISRA C++:2023.
- AUTOSAR C++14 projects move their claim to MISRA C++:2023 through its AUTOSAR correspondence table; new
  code never cites AUTOSAR.
- JSF AV C++ and HIC++ 4.0 are never primary and never part of a claim; single `hicpp-*` clang-tidy checks
  may run as ordinary checks.
- CERT is enforced through `cert-*` checks plus review of the INT, ARR, STR, MEM, ERR and CON sections;
  the repo says "CERT-checked", never "CERT-compliant".

HARD RULE: exactly one primary coding standard per language; claiming compliance ("MISRA compliant")
without the §3 artifacts in `docs/compliance/` is forbidden.

## 3. Compliance artifacts (MISRA Compliance:2020)

| Artifact | Content | Path |
|---|---|---|
| Guideline Enforcement Plan (GEP) | every claimed guideline → exactly one entry: `tool:<checker>:<check id>` or `review:<checklist item>`; a guideline without an entry blocks the claim | `docs/compliance/gep.md` |
| Guideline Re-categorization Plan (GRP) | raises categories (Advisory → Required, Required → Mandatory) or disapplies Advisory guidelines; never lowers Mandatory or Required | `docs/compliance/grp.md` |
| Deviation Permit | a pre-approved use case: pattern, conditions, risk controls, guidelines covered | `docs/compliance/permits/DP-<nn>.md` |
| Deviation Record | one instance: guideline, category, permit (if any), justification, risk and mitigation, scope, approver, date | `docs/compliance/deviations/DEV-<nnn>.md` |
| Guideline Compliance Summary (GCS) | per guideline: Compliant / Deviations / Violations / Disapplied, plus analyzer name and version | `docs/compliance/gcs-<release>.md` |

- The GCS is regenerated for every release and every analyzer upgrade; one Mandatory or Required
  guideline in state "Violations" voids the claim for that release.
- `cert`, `core-guidelines` and `none` repos keep `coding-standard.md` only; their suppressions follow
  [quality/static-analysis.md](quality/static-analysis.md).

## 4. Deviations

| Category | Deviation | Approval |
|---|---|---|
| Mandatory | never — the code changes | — |
| Required | one Deviation Record per site, or per use of a permit | a reviewer other than the author, plus the compliance owner named in PROJECT_MAP |
| Advisory | recorded non-compliance, or Disapplied in the GRP | code review |

1. Raise `DEV-<nnn>` before the merge; the PR description links it.
2. Mark the site: the analyzer's own suppression comment plus the `DEV-<nnn>` id on the same line.
3. One record covers one function; a pattern that repeats needs a permit.
4. Re-review every open record at each release; close records whose code is gone.

| Permit (template default) | Pattern | Guidelines | Conditions |
|---|---|---|---|
| DP-01 | dependency injection through function-pointer tables | Power of 10 rule 9 | table is `static const`, fully initialised at compile time, never written at runtime |
| DP-02 | memory-mapped register access | MISRA C:2025 Rule 11.4 (number: verify against the licensed standard); the MISRA C++:2023 `reinterpret_cast` rule | HAL/BSP sources only; `volatile`-qualified; address from the vendor device header |

HARD RULE: a Mandatory guideline is never deviated; a Required guideline is deviated only through an
approved `DEV-<nnn>` record that exists before the merge.

HARD RULE: every suppression of a claimed guideline carries a `DEV-<nnn>` id that resolves to a file in
`docs/compliance/deviations/`; CI fails on a suppression without one.

## 5. Tool-checkability

MISRA states that not every guideline is tool-checkable: directives and undecidable rules need review
evidence, recorded as `review:` entries in the GEP.

| Standard | Open-source coverage | Needed for a claim | Review-only part |
|---|---|---|---|
| MISRA C:2025 | Cppcheck 2.22 (2026-09-19) MISRA addon — partial, MISRA C:2012 rules | Cppcheck Premium, Helix QAC, Coverity, Parasoft C/C++test, Polyspace or Axivion (PVS-Studio: broad, uncertified) | directives, undecidable rules |
| MISRA C++:2023 | no complete open-source checker | Polyspace (all rules since R2024b), Helix QAC, Cppcheck Premium, Coverity or Parasoft | directives, undecidable rules |
| SEI CERT C / C++ | clang-tidy `cert-*` (~40 aliases), Cppcheck | no claim | rules without a check |
| C++ Core Guidelines | clang-tidy `cppcoreguidelines-*` (~40 checks), GSL types | no claim | philosophy (P) and interface (I) sections |
| Power of 10 | `misc-no-recursion`, `readability-function-size`, `-Wvla`, analyzer lane | no claim | rules 2, 5, 6 and 9 |

- The analyzer and version behind a claim are recorded in the GCS; tool pinning, lanes and SARIF gating
  are owned by [quality/static-analysis.md](quality/static-analysis.md).

HARD RULE: a MISRA claim is evidenced by an analyzer with full coverage of the claimed subset; the
open-source Cppcheck MISRA addon is never the sole evidence.

<!-- IF:lowlevel.profile=embedded -->
## 6. Power of 10 on MCU firmware

Applies to targets `mcu-baremetal` and `mcu-rtos`, on top of the primary standard.

| Rule | Kit enforcement | Owner |
|---|---|---|
| 1 — no `goto`, `setjmp`/`longjmp`, recursion | `misc-no-recursion`, grep gate | [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) |
| 2 — every loop has a fixed upper bound | the bound is a named constant; review | this doc |
| 3 — no dynamic allocation after init | link and grep gates | [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
| 4 — function ≤ 60 lines | `readability-function-size` | [standards/coding-style.md](standards/coding-style.md) |
| 5 — ≥ 2 assertions per function on average | `APP_ASSERT` count in review | [standards/error-handling.md](standards/error-handling.md) |
| 6 — data at the smallest possible scope | review | this doc |
| 7 — every return value and parameter checked | `[[nodiscard]]`, `cert-err33-c` | [standards/error-handling.md](standards/error-handling.md) |
| 8 — preprocessor limited to includes and simple macros: no `##`, no variadic or recursive macros | grep gate | [standards/coding-style.md](standards/coding-style.md) |
| 9 — one dereference level, no function pointers | review; function tables only under DP-01 (§4) | this doc |
| 10 — all warnings on, ≥ 1 analyzer daily, zero findings | warning tier T0 + analyzer lane | [build/warnings-and-hardening.md](build/warnings-and-hardening.md) · [quality/static-analysis.md](quality/static-analysis.md) |
<!-- /IF -->

<!-- IF:lowlevel.profile=embedded -->
## 7. Functional-safety standards

Process standards — out of kit scope beyond this mapping. PROJECT_MAP records the standard and level, or
`none`; the kit contributes the coding standard, tool classification and traceability.

| Standard | Levels | Structural coverage expected by level (gates: [quality/testing.md](quality/testing.md)) | Tool confidence | Code-level obligation |
|---|---|---|---|---|
| IEC 61508-3 | SIL 1–4 | statement R/HR/HR/HR · branch R/R/HR/HR · MC/DC R/R/R/HR | certified toolchain, or a validated compiler | coding standard R at SIL 1, HR at SIL 2–4 (Table A.4) |
| ISO 26262-6 / -8 | ASIL A–D | statement ++/++/+/+ · branch +/++/++/++ · MC/DC +/+/+/++ | TCL1–3 from tool impact × error detection (Part 8 §11) | declared coding standard |
| IEC 62304 | Class A–C | unit verification for B and C; metric not fixed | — | architecture for B and C, detailed design for C |
| DO-178C | DAL A–E | A: MC/DC + decision + statement · B: decision + statement · C: statement | DO-330 TQL-1…5 | 71 / 69 / 62 / 26 / 0 objectives |

- Every tool that transforms or verifies safety code (compiler, linker, analyzer, coverage, test runner,
  code generator) has a row in `safety/tool-classification.md` (impact, detection, TCL, method); TCL2 and
  TCL3 tools carry a qualification report.
- SIL 3, ASIL D and DAL A code compiles with a certified toolchain (Arm Compiler for Embedded FuSa
  6.16LTS, IAR Embedded Workbench FuSa) or with GCC/Clang qualified by validation (Solid Sands SuperTest)
  plus a use-case-bound safety manual.
- Requirements live in StrictDoc 0.30.1 (2026-09-16) or Doorstop 3.2 (2026-07-10) files under
  `docs/requirements/`; each safety requirement links ≥ 1 design element, ≥ 1 code unit and ≥ 1 test;
  CI fails on an orphan requirement.
- Pre-certified kernels: SAFERTOS (IEC 61508 SIL 3, ISO 26262 ASIL D) and the Eclipse ThreadX 6.4.x
  certified line. Zephyr targets SIL 3 with certification not before 2027, so a Zephyr-based claim carries
  its own kernel assessment.
<!-- /IF -->

## Anti-patterns

- "MISRA compliant" in a README or PROJECT_MAP with no `docs/compliance/gcs-*.md` — produce the §3
  artifacts or drop the claim.
- `cppcheck-suppress misra` or a commercial checker's suppression pragma without `DEV-` on the same line —
  raise a Deviation Record.
- AUTOSAR C++14, JSF AV C++ or HIC++ named as the primary standard — MISRA C++:2023 or Core Guidelines.
- `CMAKE_C_STANDARD 23` in a `misra-c` repo — pin C17.
- `--addon=misra` as the only evidence of a MISRA claim — an analyzer with full coverage (§5).
- A deviation of a Mandatory guideline; a Deviation Record without approver or date.
- Two primary standards for one language; "CERT compliant" in any document.
- A function-pointer table written at runtime under DP-01 — `static const` tables only.

## Sources

- MISRA C — https://misra.org.uk/misra-c/ · MISRA Compliance:2020 — https://misra.org.uk/app/uploads/2021/06/MISRA-Compliance-2020.pdf
- LDRA, MISRA overview — https://ldra.com/misra/ · LDRA, MISRA C:2025 — https://ldra.com/ldra-blog/misra-c-2025-the-whys-and-wherefores-of-whats-new/
- Perforce, MISRA C:2025 — https://www.perforce.com/blog/sca/misra-c-2025 · Perforce, MISRA C++:2023 — https://www.perforce.com/blog/qac/misra-cpp-2023-intro
- Perforce, MISRA and AUTOSAR unite — https://www.perforce.com/blog/qac/misra-and-autosar-unite-cpp-coding-guidelines-what-means
- MathWorks, MISRA C++:2023 rules and directives — https://www.mathworks.com/help/bugfinder/misra-cpp-2023-rules-and-directives.html
- SEI CERT C — https://cmu-sei.github.io/secure-coding-standards/sei-cert-c-coding-standard/ · SEI CERT C++ — https://cmu-sei.github.io/secure-coding-standards/sei-cert-cpp-coding-standard/
- C++ Core Guidelines — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines · Microsoft GSL — https://github.com/microsoft/GSL
- Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf · Zephyr coding guidelines — https://docs.zephyrproject.org/latest/contribute/coding_guidelines/index.html
- Cppcheck — https://cppcheck.sourceforge.io/ · Static analysis tools for embedded C/C++ (2026) — https://interpretica.io/research/static-analysis-tools-embedded-cpp-2026/
- Parasoft, IEC 61508 SIL requirements — https://www.parasoft.com/white-paper/satisfying-sil-requirements-with-parasoft/ · Verifysoft, ISO 26262 — https://www.verifysoft.com/en_ISO_26262_Road_Vehicles_Functional_Safety.html
- MES, ISO 26262 tool classification — https://model-engineers.com/en/blog/tool-classification-and-qualification-in-compliance-with-iso-26262/
- Johner Institute, IEC 62304 safety classes — https://blog.johner-institute.com/iec-62304-medical-software/safety-class-iec-62304/ · DO-178C — https://en.wikipedia.org/wiki/DO-178C
- StrictDoc — https://github.com/strictdoc-project/strictdoc · Solid Sands SuperTest — https://solidsands.com/products/supertest-qualification-suite

See also: [quality/static-analysis.md](quality/static-analysis.md) ·
[standards/language-editions.md](standards/language-editions.md) ·
[standards/coding-style.md](standards/coding-style.md) · [quality/testing.md](quality/testing.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)
