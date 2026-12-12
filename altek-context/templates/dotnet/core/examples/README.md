# Examples

How the reference files under `examples/` are used when code is generated for {{PROJECT_NAME}}. An example
is the full, copyable form of a contract that a standards doc only sketches; rules and numbers stay with
their owner docs, and [INDEX.md](INDEX.md) names every owner.

## 1. Catalog

| File | Shows | When |
|---|---|---|
| [directory-build-props.md](examples/directory-build-props.md) | root build files, package pins | always |
| [result-and-options.md](examples/result-and-options.md) | `Result<T>`, options, log partial | always |
| [feature-example.md](examples/feature-example.md) | one feature through every layer, with tests | always |
<!-- IF:dotnet.profile=service -->
| [program-cs-reference.md](examples/program-cs-reference.md) | the service host `Program.cs` | service |
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
| [runtimeconfig-engine.md](examples/runtimeconfig-engine.md) | engine runtimeconfig + csproj | engine |
<!-- /IF -->
<!-- IF:dotnet.trading -->
| [order-state-machine.md](examples/order-state-machine.md) | `Order` transitions and tests | trading |
<!-- /IF -->

## 2. How an agent uses an example

| Step | Rule |
|---|---|
| 1. Read the owner first | the scope line links the docs that own the values; read them before copying |
| 2. Copy to the named path | every code block is headed by its target path; the file lands there |
| 3. Rename names only | `{{ROOT_NAMESPACE}}`, subsystem names and `PREFIX_*` codes change, nothing else |
| 4. Keep the block order | property groups, conditions, attributes and comments are part of the contract |
| 5. Change together | a value changed in an owner doc changes the example in the same PR |

HARD RULE: an example is copied, never re-designed; a deviation is recorded under "Known deviations".

HARD RULE: an example introduces no rule of its own; a value with no owner doc is a defect in the example.

HARD RULE: one `Result` family, one options pattern and one logging pattern (a `[LoggerMessage]` `Log`
partial class per subsystem) per repository — the ones shown in
[examples/result-and-options.md](examples/result-and-options.md).

## 3. Replace generic examples with real code

When the repository has a mature feature, replace `examples/feature-example.md` with a doc derived from the
real code (real paths, option names, codes) and add one example per genuinely complex flow. Every example
file is registered in [INDEX.md](INDEX.md) with a one-line gloss; an unregistered example is not read.

## Anti-patterns

- A "simplified copy" of an example written from memory — copy the block, then rename.
- A second `Result` shape or `_logger.LogInformation($"…")` beside the example's `[LoggerMessage]` partials.
- Root build properties pasted into a `.csproj` — the props example is the root file, not a csproj template.

## Sources

- Customize your build — https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-by-directory
- Options pattern in .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/options
- Logging source generation —
  https://learn.microsoft.com/en-us/dotnet/core/extensions/logging/source-generation

See also: [development/ai-rules.md](development/ai-rules.md) ·
[development/feature-checklist.md](development/feature-checklist.md) · [INDEX.md](INDEX.md)
