# Dependency Management

Which third-party code {{PROJECT_NAME}} may use and how it arrives: the package-manager decision, pinning and
lockfiles, the `external/` rules, upgrades, and the license and SBOM inputs. NOT here: how packages enter the
CMake graph ([build/cmake.md](build/cmake.md) §5), SBOM generation, signing and vulnerability scanning
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)), the folder layout
([architecture/project-structure.md](architecture/project-structure.md)).

## 1. Choosing the channel

This repo: `{{PACKAGE_MANAGER}}` (`lowlevel.package_manager`), recorded in an ADR
([development/documentation.md](development/documentation.md)).

| Situation | Channel | Committed artifacts |
|---|---|---|
| Cross-compiled targets, Linux trading engines, private binary packages, several host/target profiles | Conan 2 (2.32.0, 2026-08-31) | `conanfile.py`, `profiles/<name>`, `conan.lock` |
| Windows/MSVC-first repos, Visual Studio integration | vcpkg manifest mode (2026.07.29) | `vcpkg.json` with `builtin-baseline`, `vcpkg-configuration.json` for registries |
| Every dependency is header-only or test/bench-only (GoogleTest, Catch2, google/benchmark) | CMake FetchContent | `cmake/deps.cmake`, `external/MANIFEST.yaml` |
| Code that must be patched, a binary-only vendor library, or an air-gapped build | vendored under `external/` | `external/<lib>/`, `external/MANIFEST.yaml` |
| Repo built with Bazel 9 (9.2.0, 2026-07-13) or Meson (1.12.1, unverified) | the build system's own | `MODULE.bazel` + `MODULE.bazel.lock` (Bzlmod only); `subprojects/*.wrap` with `source_hash` |

- The first compiled runtime dependency moves a FetchContent-only repo to Conan 2 or vcpkg (one PR + ADR).
- Consumption stays package-manager-agnostic: CMake sees `find_package()` and imported targets only
  ([build/cmake.md](build/cmake.md) §5), so switching the channel never edits a component's `CMakeLists.txt`.

HARD RULE: every dependency has exactly one supply channel — a repo on Conan 2 or vcpkg takes test frameworks
from it too, and the same library never arrives through two channels.

## 2. Pinning and lockfiles

| Channel | Pin | Lock and CI install |
|---|---|---|
| Conan 2 | `requires` with exact versions or ranges; host and target `profiles/<name>` pin compiler, compiler version, `compiler.cppstd`, `build_type`, `arch` | `conan.lock` (recipe revisions) committed; CI runs `conan install … --lockfile=conan.lock`, never `--lockfile-partial`; production builds resolve from the project's mirror remote only |
| vcpkg | `builtin-baseline` = a vcpkg commit SHA; `version>=` per direct dependency; `overrides` for exact pins | no lockfile exists — baseline + `overrides` are the pin; CI sets `VCPKG_BINARY_SOURCES`; classic mode (`vcpkg install <port>`) is forbidden |
| FetchContent | `GIT_TAG` = a 40-character commit SHA with a `# vX.Y.Z` comment, or a release `URL` + `URL_HASH SHA256=…` | the declaration is the lock; `external/MANIFEST.yaml` repeats name, version and hash |
| Vendored / git submodule | one upstream tag or commit per `external/<lib>/` (a submodule's gitlink SHA) | `external/MANIFEST.yaml` entry |

- Conan integration: `CMakeToolchain` + `CMakeDeps` generators, or the cmake-conan dependency provider
  (CMake ≥ 3.24, Conan ≥ 2.0.5) wired through the preset.
- The compiler of record is `{{TOOLCHAIN}}`; toolchains and CI images are pinned per
  [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md).

HARD RULE: every dependency resolves to an immutable identity — an exact version with a committed
`conan.lock`, a vcpkg `builtin-baseline` plus `overrides`, a 40-character commit SHA, or an archive with
`URL_HASH SHA256`; `GIT_TAG main`, a branch name, `latest` or an unlocked version range never builds.

## 3. The `external/` directory

- Holds third-party sources only, each `external/<lib>/` byte-identical to one upstream tag or commit; project
  code, wrappers and fixes never live there.
- Local changes are patch files `external/patches/<lib>/NNNN-<slug>.patch`, each naming the upstream issue
  or pull request it tracks; the build applies them to a copy in the build tree (FetchContent
  `PATCH_COMMAND`), so the files under `external/<lib>/` stay byte-identical to upstream.
- An update replaces the whole `external/<lib>/` from the new upstream tag in its own PR and re-applies or
  drops each patch.
- Vendored code is outside project style and analysis: `external/.clang-format` disables formatting
  ([standards/coding-style.md](standards/coding-style.md)), and it is built as `SYSTEM`, `EXCLUDE_FROM_ALL`.
- No third-party code in `src/`, `include/` or `libs/` — vendor it here with a manifest entry.
- SG14 `inplace_function`, the allocation-free owning callable of
  [standards/modular-design-cpp.md](standards/modular-design-cpp.md), is vendored as `external/sg14/` at a
  pinned commit of the WG21 SG14 repository, with its manifest entry.

## 4. Inventory, licenses and SBOM inputs

`external/MANIFEST.yaml` lists every FetchContent and vendored component; Conan and vcpkg components are
listed by their lock or manifest. Each entry carries `name`, `version`, `upstream` (URL), `commit` or
`sha256`, `license` (SPDX identifier) and `purl` where one exists; an unknown license is written
`NOASSERTION`, never omitted.

| License class | SPDX examples | Rule |
|---|---|---|
| Permissive | `MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0`, `BSL-1.0`, `Zlib`, `ISC` | allowed |
| Weak copyleft | `LGPL-2.1-only`, `LGPL-3.0-only`, `MPL-2.0` | allowed with an ADR stating how the obligations are met (relinking for LGPL, file-level source for MPL) |
| Strong copyleft | `GPL-2.0-only`, `GPL-3.0-only`, `AGPL-3.0-only` | not linked into a shipped binary unless an ADR accepts the product license consequence |
| Registration or commercial terms | a stack that requires registering for commercial use | ADR plus the license record in `docs/licenses/` |
| Unknown | `NOASSERTION` | blocks the release until resolved |

| Channel | Input the SBOM step reads ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)) |
|---|---|
| Conan 2 | `conan.lock` and the recipe metadata (licenses come from the Conan cache) |
| vcpkg | `<installed>/<triplet>/share/<port>/vcpkg.spdx.json` per port (SPDX 2.3) |
| FetchContent, vendored | `external/MANIFEST.yaml` |

HARD RULE: no dependency merges without its inventory entry and SPDX license; a `NOASSERTION` entry, or a
strong-copyleft library in a shipped binary without an accepting ADR, blocks the release.

## 5. Adding and upgrading

- A new shipped dependency lands with its inventory entry and license class in the PR that first uses it; a
  new framework (test, logging, crypto, RTOS, protocol stack) also gets an ADR naming the alternatives.
- A dependency-update tool opens bump PRs where it supports the channel (OpenSSF Scorecard
  `Dependency-Update-Tool`), and each release checklist records the outdated-dependency review.
- Vulnerability-driven bumps: [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md).

HARD RULE: a version bump is its own PR — one dependency (or one coupled set), the lock or baseline diff, the
upstream changelog link and a green full CI matrix; a bump never rides in a feature PR.

<!-- IF:lowlevel.profile=embedded -->
- SDK-managed firmware takes the SDK and its modules from its manifest: every `west.yml` project `revision`
  is a tag or commit SHA, never a branch; SDK versions and support windows:
  [standards/platform-sdks.md](standards/platform-sdks.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- A bump of a hot-path library (codec, logger, queue, allocator) carries the before/after record of
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
- Binary-only venue or NIC vendor libraries live in `external/<vendor>/<version>/` with their `sha256` in
  `external/MANIFEST.yaml`; one adapter component wraps them
  ([architecture/architecture.md](architecture/architecture.md)).
<!-- /IF -->

## Anti-patterns

- `GIT_TAG main`, `GIT_TAG master`, `GIT_TAG HEAD`, a branch or short SHA in `GIT_TAG` — the 40-character SHA.
- `FetchContent_Declare(` with `URL` but no `URL_HASH` — add `URL_HASH SHA256=`.
- `vcpkg install <port>` in a script or README; `vcpkg.json` without `builtin-baseline` — manifest mode
  with a baseline.
- `conan install` without `--lockfile`, or with `--lockfile-partial` in CI — the committed `conan.lock`.
- The same library from Conan and FetchContent — one channel.
- Edited files under `external/<lib>/` — a patch in `external/patches/<lib>/`.
- Third-party sources in `src/`, `include/` or `libs/` — vendor under `external/` with a manifest entry.
- A manifest entry without `license:` — an SPDX identifier, or `NOASSERTION` plus an issue.
- A version bump inside a feature PR — a separate bump PR.

## Sources

- Conan 2 documentation (2.32.0) — https://docs.conan.io/2/introduction.html · cmake-conan —
  https://github.com/conan-io/cmake-conan
- vcpkg versioning reference — https://learn.microsoft.com/en-us/vcpkg/users/versioning · vcpkg SBOM —
  https://learn.microsoft.com/en-us/vcpkg/reference/software-bill-of-materials
- Conan 2 SBOMs — https://docs.conan.io/2/security/sboms.html
- CMake FetchContent — https://cmake.org/cmake/help/latest/module/FetchContent.html · Using Dependencies Guide —
  https://cmake.org/cmake/help/latest/guide/using-dependencies/index.html
- Pitchfork Layout (`external/`) — https://github.com/vector-of-bool/pitchfork
- Comparing vcpkg and Conan 2 — https://gist.github.com/MangaD/5b71f03384982387b207959d7c543695
- OSV-Scanner supported lockfiles — https://google.github.io/osv-scanner/supported-languages-and-lockfiles/
- Bazel 9.0.0 release notes — https://github.com/bazelbuild/bazel/releases/tag/9.0.0 · Meson 1.9.0 release notes —
  https://mesonbuild.com/Release-notes-for-1-9-0.html

See also: [build/cmake.md](build/cmake.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md)
