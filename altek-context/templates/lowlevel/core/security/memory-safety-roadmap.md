# Memory-safety roadmap

How {{PROJECT_NAME}} answers the government memory-safety posture for C and C++ products: the roadmap
artifact, component ranking, the order of mitigations and the trigger for a memory-safe-language component.
NOT here: the mitigations' mechanics — hardened libraries and Safe Buffers
([standards/buffers-and-strings.md](standards/buffers-and-strings.md)), flag tiers
([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), sanitizer and fuzz lanes
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).

## 1. Posture

| Date | Body | Artifact | Expectation for C/C++ products |
|---|---|---|---|
| 2024-02-26 | ONCD | Back to the Building Blocks | adopt memory-safe languages; measure memory safety |
| 2025-01-17 | CISA + FBI | Product Security Bad Practices v2 | new critical-infrastructure product lines in C/C++ are a bad practice; existing products publish a memory-safety roadmap by 2026-01-01 unless support ends before 2030-01-01 |
| 2025-06-24 | CISA + NSA | Memory Safe Languages: Reducing Vulnerabilities in Modern Software Development | phased transition; hardening, tooling and training as interim measures |
| 2026-03-28 | WG21 | C++26 technically complete; ISO publication expected late 2026 | hardened standard library (P3471), erroneous behaviour for uninitialized reads (P2795), contracts (P2900); safety profiles (P3081) deferred to C++29 |

- The guidance is non-binding but reaches procurement questionnaires and EU CRA reviews; the kit therefore
  requires the roadmap for every product whose support ends after 2030-01-01.
- A product whose support ends before 2030-01-01 records that date as its exemption in the roadmap header.

## 2. The roadmap artifact

`docs/security/memory-safety-roadmap.md`, one per repository:

| Section | Content |
|---|---|
| Header | product, support end date, owning role, `Reviewed: YYYY-MM-DD` |
| Inventory | one row per `libs/` component and per third-party C/C++ library linked into a shipped binary: language and edition, class (§3), current and next step (§4), due date |
| Language decisions | one entry per new E1/E2 component (§5), with its ADR link |
| Third-party controls | per third-party library that cannot climb the ladder: boundary fuzzing, isolation (process, partition, MPU region), update cadence ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)) |
| Metrics | the §6 table, one column per quarter |
| Exceptions | every component below M2, each with its ADR |

```text
| Component       | Lang  | Class | Step | Next                                | Due        |
|-----------------|-------|-------|------|-------------------------------------|------------|
| frame_codec     | C++20 | E1    | M2   | M3: unsafe-buffer fences 7 → 0      | YYYY-MM-DD |
| vendor_tls (3p) | C     | E2    | M2   | fuzz the record-layer calls into it | YYYY-MM-DD |
```

HARD RULE: `docs/security/memory-safety-roadmap.md` exists, its `Reviewed:` date is at most 92 days old, and
its inventory lists every `libs/` component and every third-party C/C++ library linked into a shipped binary;
the PR that adds either one adds its row.

HARD RULE: every inventory row names its next step and a due date; a missed date is re-planned in the
quarterly review through an ADR, never moved silently.

## 3. Ranking by exposure

| Class | The component … | Examples |
|---|---|---|
| E1 | parses input from outside the trust boundary: network, radio, USB, removable media, update images | wire codecs, protocol stacks, OTA image parser, file importers |
| E2 | implements a security function: crypto, keys, authentication, signature verification, secure storage | TLS integration, image verification, key store |
| E3 | runs with privilege: bootloader, secure world, kernel module, root or capability-holding service | bootloader, TF-M partition, privileged helper |
| E4 | handles trusted or internal data only | configuration loader, journal reader, pure computation |

- Work order: E1 → E2 → E3 → E4; within a class, code that runs before authentication comes first.
- A component that fits two classes takes the lower number.

## 4. Mitigation ladder

| Step | Mitigation | Done when | Mechanics |
|---|---|---|---|
| M1 | production hardening tier on every shipped binary: hardened standard library, FORTIFY, stack protection | the release preset applies T1 (hosted) or T1-MCU | [build/warnings-and-hardening.md](build/warnings-and-hardening.md) |
| M2 | sanitizer lanes and a fuzz target per E1/E2 entry point | the component passes the ASan+UBSan and TSan lanes; its fuzz target runs in CI | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
<!-- IF:lowlevel.language=cpp -->
| M3 · C++ | bounds safety: Safe Buffers migration to `std::span` / `std::string_view` | `-Wunsafe-buffer-usage` clean with 0 `unsafe_buffer_usage` fences | [standards/buffers-and-strings.md](standards/buffers-and-strings.md) |
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
| M3 · C | bounds safety: bounded C APIs and checked wire buffers; T3 UB trapping where the target allows it | no banned call; T3 flags in the release preset | [standards/buffers-and-strings.md](standards/buffers-and-strings.md) |
<!-- /IF -->
| M4 | control-flow integrity: `APP_CFI` — `-fsanitize=cfi` or `-fsanitize=kcfi` | the switch is on in the release preset | [build/warnings-and-hardening.md](build/warnings-and-hardening.md) |
| M5 | hardware memory safety the product's silicon provides (§7) | enabled per target | §7 |
| M6 | memory-safe language | the component is replaced | §5 |

- M1 and M2 are mandatory through their owner docs; the roadmap tracks M3–M6 with dates and lists any M1 or M2
  gap under Exceptions.
- A component's next step is its lowest undone step; M6 is decided when a component is created (§5).

HARD RULE: no roadmap step depends on a feature that no shipping toolchain or target silicon provides — C++26
safety profiles (deferred to C++29), `-std=c++26` features, experimental compiler flags, hardware outside the
product's bill of materials.

## 5. New components: the language decision

- Trigger: a new E1 or E2 component, or the rewrite of one.
- The decision lands in the roadmap before the component's first merge: Rust, or C/C++ with its blocker
  named — a C/C++-only SDK or venue API, a measured hot path, no supported Rust target or qualified compiler
  for the device.
- A C/C++ decision starts the component at M3 in its first PR: C++ compiles clean under
  `-Wunsafe-buffer-usage` with 0 fences and its tests run the test-lane hardening row (libc++ `EXTENSIVE`,
  libstdc++ `_GLIBCXX_ASSERTIONS`); C meets the M3 · C row; a fuzz target exists either way.
- An existing component moves to M6 only through its own ADR, in §3 order — never a repository-wide rewrite.
- Evidence for mixed fleets: production operators run C++ and Rust services side by side at comparable
  performance and keep venue- and SDK-bound hot paths in C++ (Databento, §Sources).
<!-- IF:lowlevel.rust -->
- Criteria, toolchain pin and interop of a Rust component: [rust/rust-components.md](rust/rust-components.md).
<!-- /IF -->

HARD RULE: a new E1 or E2 component merges only after the roadmap records its language decision; a C or C++
decision names the blocker that rules out Rust and meets M3 from its first PR.

## 6. Metrics — reported every quarter

| Metric | Source | Target |
|---|---|---|
| shipped binaries on the hardened-library Release row | release presets and the `exe` lines of `cmake/hotpath.txt` | 100 % except the listed hot executables |
| `unsafe_buffer_usage` fences (C++) | CI count ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)) | never rises; 0 by the inventory due dates |
| E1/E2 entry points with a fuzz target | inventory vs `tests/fuzz/` | 100 % |
| sanitizer and fuzz findings in the quarter | CI issues | listed with their fix PRs |
| new E1/E2 components without a language decision | §5 entries | 0 |

## 7. Hardware

| Mechanism | Targets | Roadmap use |
|---|---|---|
| HWASan: AArch64 top-byte ignore, 8-bit tags, 1/256 miss, 10–35 % memory | AArch64 Linux or Android | staging lane where ASan memory is prohibitive — never the only lane |
| MTE, Arm memory tagging | AArch64 parts that implement it | an M5 step only on silicon the product ships |
| PAC + BTI (`-mbranch-protection=standard`), CET (`-fcf-protection=full`) | AArch64, x86-64 hosted | already part of M1 (T1) |
<!-- IF:lowlevel.profile=embedded -->
| MPU regions, stack-limit guards | Cortex-M | [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
<!-- /IF -->
<!-- IF:lowlevel.secure_boot -->
| TrustZone-M isolation (TF-M isolation levels) | Armv8-M | [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md) |
<!-- /IF -->
| CHERI capabilities | CHERI-extended cores | watch item; never a step before the product ships on such silicon |

## Anti-patterns

- A roadmap whose rows all read `rewrite in Rust` with no class or due date — rank by §3, dated ladder steps.
- `[[profiles::enforce` or "C++26 profiles" as a roadmap step — deferred to C++29; use M1–M4 now.
- `#pragma clang unsafe_buffer_usage begin` inside a component created after the roadmap — new components
  start with 0 fences.
- HWASan or MTE as the only memory-error lane — the ASan+UBSan and TSan lanes stay.
- A vendor or third-party C library missing from the inventory — list it with its compensating controls.
- A `Reviewed:` date older than 92 days; a passed `Due` date without an ADR.
- A roadmap kept only in a questionnaire or wiki — `docs/security/memory-safety-roadmap.md` is the record.

## Sources

- CISA and FBI, Product Security Bad Practices v2 (2025-01-17) — https://www.cisa.gov/resources-tools/resources/product-security-bad-practices
- CISA and NSA, Memory Safe Languages (2025-06-24) — https://www.cisa.gov/resources-tools/resources/memory-safe-languages-reducing-vulnerabilities-modern-software-development
- ONCD, Back to the Building Blocks (2024-02-26) — https://bidenwhitehouse.archives.gov/oncd/briefing-room/2024/02/26/press-release-technical-report/
- Herb Sutter, C++26 is done (2026-03-29) — https://herbsutter.com/2026/03/29/c26-is-done-trip-report-march-2026-iso-c-standards-meeting-london-croydon-uk/
- wro.cpp, Memory safety in C++26 and beyond — https://wrocpp.github.io/toolset/memory-safety-cpp26-and-beyond/
- WG21 P3081R2, Core safety profiles — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2025/p3081r2.pdf
- Google Security Blog, Retrofitting spatial safety to hundreds of millions of lines of C++ — https://security.googleblog.com/2024/11/retrofitting-spatial-safety-to-hundreds.html
- libc++ Hardening Modes — https://libcxx.llvm.org/Hardening.html · Clang Safe Buffers — https://clang.llvm.org/docs/SafeBuffers.html
- Clang Control Flow Integrity — https://clang.llvm.org/docs/ControlFlowIntegrity.html
- Clang HWASan design — https://clang.llvm.org/docs/HardwareAssistedAddressSanitizerDesign.html
- Databento, Rust vs C++ for trading systems — https://databento.com/blog/rust-vs-cpp

See also: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)
