# Example: formatter, linter, editor and hook configs

Reference tool files of {{PROJECT_NAME}}, each block copied to the path in its heading; `app` stands for the
package name in [PROJECT_MAP.md](PROJECT_MAP.md). Values belong to the docs named in §1 — style is
[standards/coding-style.md](standards/coding-style.md), the analysis gate is
[quality/static-analysis.md](quality/static-analysis.md); the rules here only fix how the files fit together.

## 1. File map

| Path (from `{{REPO_ROOT}}`) | § | Values owned by |
|---|---|---|
| `.clang-format`, `external/.clang-format` | 2 | keys and include order: [standards/coding-style.md](standards/coding-style.md) §2, §4 |
| `.clang-tidy` | 3 | checks, error set, header filter: [quality/static-analysis.md](quality/static-analysis.md) · `CheckOptions` (naming, function size): [standards/coding-style.md](standards/coding-style.md) §3, §6 |
<!-- IF:lowlevel.language=c -->
| `libs/<component>/.clang-tidy` (each C component of a mixed repository) | 3 | the C naming column of [standards/coding-style.md](standards/coding-style.md) §3 |
<!-- /IF -->
| `docs/analysis/disabled-checks.md` | — | one row (check, reason, owner) per `-<check>` of §3: [quality/static-analysis.md](quality/static-analysis.md) |
| `.editorconfig` | 4 | [standards/coding-style.md](standards/coding-style.md) |
| `.pre-commit-config.yaml` | 5 | hook pins: [standards/coding-style.md](standards/coding-style.md) · stage: [quality/ci-pipeline.md](quality/ci-pipeline.md) §2 · secret scan: [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |

## 2. `.clang-format` and `external/.clang-format`

```yaml
# .clang-format — clang-format 23 (LLVM 23.1.2, 2026-09-22); one file for C and C++
BasedOnStyle: LLVM
ColumnLimit: 100
IndentWidth: 4
UseTab: Never
PointerAlignment: Left
DerivePointerAlignment: false
InsertBraces: true
InsertNewlineAtEOF: true
SortIncludes: CaseSensitive
IncludeBlocks: Regroup
IncludeIsMainRegex: '(_test)?$'
MainIncludeChar: Any                      # own header as <app/…> stays main (option unverified)
IncludeCategories:                        # 1 · own header: priority 0 through IncludeIsMainRegex
  - Regex: '^("|<app/)'                   # 2 · project headers, included as <app/<component>/…>
    Priority: 2
  - Regex: '^<(sys|arpa|net|netinet|linux)/'
    Priority: 5
  - Regex: '^<[a-z0-9_]+\.h>$'            # 5 · C standard library and OS (with the line above)
    Priority: 5
  - Regex: '^<[a-z0-9_]+>$'               # 4 · C++ standard library
    Priority: 4
  - Regex: '^<'                           # 3 · third-party and SDK headers
    Priority: 3
```

```yaml
# external/.clang-format — vendored code keeps its upstream layout
DisableFormat: true
SortIncludes: Never
```

- `IncludeBlocks: Regroup` puts one blank line between groups; `IncludeIsMainRegex` pairs `codec_test.cpp`
  with `codec.hpp`. `DerivePointerAlignment: false` keeps `Left` in force when a repo picks `Google` as base.
- `InsertBraces` changes tokens, not only whitespace, and clang-format documents it as a possible source of
  wrong formatting: its first repository-wide run is a separate, reviewed commit.

## 3. `.clang-tidy`

```yaml
# .clang-tidy (repository root) — clang-tidy 23 (LLVM 23.1.2)
# Each "-<check>" below has a row (check, reason, owner) in docs/analysis/disabled-checks.md.
Checks: >-
  -*, bugprone-*, cert-*, clang-analyzer-*, concurrency-*, cppcoreguidelines-*, misc-*,
  modernize-*, performance-*, portability-*, readability-*,
  -modernize-use-trailing-return-type
WarningsAsErrors: >-
  bugprone-*, cert-*, clang-analyzer-*, concurrency-*, cppcoreguidelines-*, misc-include-cleaner
HeaderFilterRegex: '.*/(include|src|libs|tests)/.*'
ExcludeHeaderFilterRegex: '.*/(external|build)/.*'
CheckOptions:
  readability-function-cognitive-complexity.Threshold: 25
  readability-function-size.BranchThreshold: 15
  cppcoreguidelines-macro-usage.AllowedRegexp: '^APP_'
  cppcoreguidelines-avoid-do-while.IgnoreMacros: true
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
  readability-function-size.LineThreshold: 60
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux or lowlevel.target=linux-server -->
  readability-function-size.LineThreshold: 80
<!-- /IF -->
  readability-identifier-naming.FunctionCase: lower_case
  readability-identifier-naming.VariableCase: lower_case
  readability-identifier-naming.ParameterCase: lower_case
  readability-identifier-naming.MacroDefinitionCase: UPPER_CASE
<!-- IF:lowlevel.language=cpp -->
  readability-identifier-naming.NamespaceCase: lower_case
  readability-identifier-naming.ClassCase: CamelCase
  readability-identifier-naming.StructCase: CamelCase
  readability-identifier-naming.EnumCase: CamelCase
  readability-identifier-naming.TypeAliasCase: CamelCase
  readability-identifier-naming.TemplateParameterCase: CamelCase
  readability-identifier-naming.MethodCase: lower_case
  readability-identifier-naming.MemberCase: lower_case
  readability-identifier-naming.PrivateMemberSuffix: _
  readability-identifier-naming.ProtectedMemberSuffix: _
  readability-identifier-naming.ConstexprVariableCase: CamelCase
  readability-identifier-naming.ConstexprVariablePrefix: k
  readability-identifier-naming.ScopedEnumConstantCase: CamelCase
  readability-identifier-naming.ScopedEnumConstantPrefix: k
<!-- /IF -->
```

- `-*` then enumerated groups keeps other projects' modules (`abseil-*`, `google-*`, `fuchsia-*`) off; the
  error set gates as zero new findings against the baseline
  ([quality/static-analysis.md](quality/static-analysis.md)).
- `HeaderFilterRegex` reports first-party headers; `external/`, `build/_deps/`, system headers stay silent.
- Runs read a host database (`-p build/dev` locally, `build/ci` in CI): a `cross-*` database carries GCC-only
  driver flags such as `--specs=` that Clang rejects.
- `AllowedRegexp: '^APP_'` and `IgnoreMacros: true` admit the macros of
  [standards/coding-style.md](standards/coding-style.md) §7 — `APP_` assertion, export and logging macros with
  `do { … } while (0)` bodies — without per-definition `NOLINT`s.
<!-- IF:lowlevel.language=c -->

```yaml
# libs/<component>/.clang-tidy — each C component of a mixed repository. A C-only repository puts these
# keys into the root CheckOptions instead and has no nested file.
InheritParentConfig: true
CheckOptions:
  readability-identifier-naming.StructCase: lower_case
  readability-identifier-naming.EnumCase: lower_case
  readability-identifier-naming.TypedefCase: lower_case
  readability-identifier-naming.TypedefSuffix: _t
  readability-identifier-naming.EnumConstantCase: UPPER_CASE
```

- A C component of a mixed repository without this file is checked against the C++ naming of the root file.
- Identifier naming reads the `.clang-tidy` nearest to each declaration (`GetConfigPerFile`, default
  `true`), so a C header keeps C naming when a C++ translation unit includes it.
- The `<mod>_` prefix of C functions and types is a review item of
  [standards/modular-design-c.md](standards/modular-design-c.md); no check enforces it.
<!-- /IF -->

## 4. `.editorconfig`

```ini
# .editorconfig — whitespace for every file type; C and C++ are re-checked by clang-format
root = true

[*]
charset = utf-8
end_of_line = lf
insert_final_newline = true
trim_trailing_whitespace = true
indent_style = space
indent_size = 4

[*.{json,yml,yaml}]
indent_size = 2

[Makefile]
indent_style = tab
```

## 5. `.pre-commit-config.yaml`

```yaml
# .pre-commit-config.yaml — format and tidy before each commit; CI re-runs every check
repos:
  - repo: https://github.com/cpp-linter/cpp-linter-hooks
    rev: v1.6.0                                   # tag and date (unverified)
    hooks:
      - id: clang-format
        args: [--style=file, --version=23]
      - id: clang-tidy                            # reads build/dev/compile_commands.json
        args: [--version=23, -p=build/dev]
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.30.1                                  # 8.30 series; exact tag and date (unverified)
    hooks:
      - id: gitleaks
```

- `pre-commit install` once per clone; the clang-tidy hook needs a configured `dev` preset
  (`cmake --preset dev`).
- The repository's one CMake formatter (gersemi or cmake-format, version unverified) joins as a third repo
  pinned to the version CI runs.

## Anti-patterns

- `Checks: '*'` or `WarningsAsErrors: '*'`; a `-<check>` without its `disabled-checks.md` row.
- `HeaderFilterRegex: '.*'` — reports third-party headers from `external/` and `build/_deps/`.
- A nested `.clang-tidy` without `InheritParentConfig: true` — it replaces the root file and drops every
  root check.
- `readability-identifier-naming.StructCase` twice in one `CheckOptions` — C naming lives in the component
  file (§3).
- A `.clang-format` outside the root and `external/`; `DisableFormat: true` outside `external/`.
- `rev: main`, `rev: master`, or a `--version=` other than the CI major in `.pre-commit-config.yaml`.
- `clang-tidy -p build/cross-…` — a host database (`build/dev`, `build/ci`).
- `.editorconfig` without `root = true` — settings from directories above the repository leak in.

## Sources

- Clang-Format Style Options — https://clang.llvm.org/docs/ClangFormatStyleOptions.html
- Clang-Tidy documentation — https://clang.llvm.org/extra/clang-tidy/
- Clang-Tidy checks list — https://clang.llvm.org/extra/clang-tidy/checks/list.html
- readability-function-cognitive-complexity — https://clang.llvm.org/extra/clang-tidy/checks/readability/function-cognitive-complexity.html
- EditorConfig — https://editorconfig.org/
- cpp-linter-hooks — https://github.com/cpp-linter/cpp-linter-hooks
- gitleaks — https://github.com/gitleaks/gitleaks
- LLVM releases (llvmorg-23.1.2) — https://github.com/llvm/llvm-project/releases

See also: [standards/coding-style.md](standards/coding-style.md) ·
[quality/static-analysis.md](quality/static-analysis.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md)
