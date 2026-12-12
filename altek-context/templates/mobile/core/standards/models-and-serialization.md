# Models and Serialization

Two model kinds, one direction. Server JSON becomes a `*Dto` at the network boundary, the
repository maps it to an immutable entity exactly once, and nothing above the repository sees
wire shapes. Parsing is defensive because server data is untrusted input, not a type.

## DTO vs entity

| Kind | Lives in | Knows JSON | Nullability | Consumed by |
|---|---|---|---|---|
| `XxxDto` (wire) | `features/<f>/data/dto/<name>_dto.dart` | yes: `fromJson`/`toJson` only | nullable or `@Default` for every field the API may omit | sources, repository impl |
| `XxxRequestDto` (outgoing) | same folder | `toJson` only, `include_if_null: false` | mirrors the endpoint contract | remote source |
| `Xxx` (entity) | `features/<f>/domain/entities/<name>.dart` | never | non-nullable; rich types (`DateTime`, enums, `OrderId`) | view models, screens, use cases |
| UI model | `features/<f>/presentation/models/<name>_ui_model.dart` | never | derived from entities for one screen | screens |

- A DTO doubles as the entity only when it has ≤ 5 fields, no enum, no date and no money; the
  file then carries `// DTO == entity` on line 1 and the repository still returns it as the entity type.
- Ids are `extension type const OrderId(String value) {}` in the entity file; the compiler rejects
  an `OrderId` where a `UserId` is expected at zero runtime cost.
- Money is `int` minor units or a decimal `String` on the wire and a `Money` value type (`lib/core/utils/money.dart`,
  [architecture/project-structure.md](architecture/project-structure.md)) in the entity. Never `double`. The
  `{{RESOURCE}}` below carries lines and money on purpose (nested list, enum, value type); the leaner shape in
  [examples/feature-example.md](examples/feature-example.md) follows the same rules.

HARD RULE: `presentation/` and `domain/` never import a `*_dto.dart` file or call `fromJson`/`toJson`;
wire shapes end in `data/`.

## freezed + json_serializable conventions

freezed 4.0.2 (2026-09) + json_serializable 6.14.1 (2026-08), json_annotation ^4.12.0, built by
build_runner 2.16.1 (2026-09). Project-wide options live in one `build.yaml`, never per class:

```yaml
targets:
  $default:
    builders:
      json_serializable:
        options:
          field_rename: snake      # camelCase in Dart, snake_case on the wire
          checked: true            # CheckedFromJsonException names the offending key
          explicit_to_json: true   # nested DTOs serialize fully
          include_if_null: false
```

```dart
// lib/features/{{RESOURCES}}/data/dto/{{RESOURCE}}_dto.dart
import 'package:freezed_annotation/freezed_annotation.dart';
part '{{RESOURCE}}_dto.freezed.dart';
part '{{RESOURCE}}_dto.g.dart';

@freezed
abstract class {{RESOURCE_CLASS}}Dto with _${{RESOURCE_CLASS}}Dto {
  const factory {{RESOURCE_CLASS}}Dto({
    required String id,
    required DateTime updatedAt,                       // ISO-8601 with offset on the wire
    @Default(<{{RESOURCE_CLASS}}LineDto>[]) List<{{RESOURCE_CLASS}}LineDto> lines,
    @JsonKey(unknownEnumValue: {{RESOURCE_CLASS}}StatusDto.unknown)
    @Default({{RESOURCE_CLASS}}StatusDto.unknown) {{RESOURCE_CLASS}}StatusDto status,
    int? totalMinor,                                   // minor units, never double
    String? note,
  }) = _{{RESOURCE_CLASS}}Dto;

  factory {{RESOURCE_CLASS}}Dto.fromJson(Map<String, Object?> json) =>
      _${{RESOURCE_CLASS}}DtoFromJson(json);
}

@JsonEnum(fieldRename: FieldRename.snake)
enum {{RESOURCE_CLASS}}StatusDto { pending, confirmed, shipped, cancelled, unknown }
```

| Rule | Why |
|---|---|
| `@freezed abstract class X with _$X` for single-constructor, `sealed class X with _$X` for unions | required since freezed 3.0 (unverified); a bare `class` fails codegen |
| No `final` inside constructor parameters | Dart 3.13 (2026-08) syntax; freezed 4 rejects it |
| Exhaustive `switch` on unions and enums; `.when(` / `.map(` never used | pattern matching is checked by the compiler, `when`/`map` are opt-in legacy |
| `@JsonKey(name:)` only when a wire name is not the snake_case of the Dart name | `field_rename: snake` covers the rest |
| Every enum has an `unknown` member + `unknownEnumValue` + `@Default(.unknown)` | a new server value must never crash a release build |
| `const factory` + `const` constructors everywhere | equality, `copyWith`, cheap widget rebuilds |
| One DTO per endpoint shape; never reuse a list item DTO for a detail response | the detail endpoint grows fields the list omits |

## Defensive parsing

Server data is untrusted. The DTO absorbs shape drift; the mapper enforces invariants.

| Situation | Rule |
|---|---|
| Field the API may omit or null | nullable type or `@Default(...)`; never `required` + non-nullable unless the contract says so |
| Value of the wrong type (`"42"` for `int`) | `checked: true` turns it into `CheckedFromJsonException` with key + path; a `@JsonKey(fromJson: _readInt)` helper accepts `int | num | String` where the backend is known to be sloppy |
| Unknown enum string | `unknownEnumValue: X.unknown`; the entity keeps `unknown`, the UI renders a neutral state via exhaustive `switch`, never `default:` |
| Dates | wire = ISO-8601 with offset (or epoch ms → `DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)`); the mapper calls `.toUtc()`; local time appears only in formatters ([standards/i18n-and-formatting.md](standards/i18n-and-formatting.md)) |
| Nested object or list | typed DTO fields; never `json['x'] as Map<String, dynamic>` or `as List<dynamic>` in hand-written code |
| Hand-written `fromJson` (≤ 5 tiny models, stated in the file) | `is` checks before use, `?.toString()`, `int.tryParse`, `DateTime.tryParse`; never `parse`, never `as T` on server data |
| Invariant violation (order without lines, negative total) | the mapper throws `FormatException('<entity>: <invariant>')`; the repository catches it and calls `ErrorMapper.toFailure` ([standards/error-handling.md](standards/error-handling.md)) |
| JSON body > 50 KB | decoded off the UI isolate ([standards/performance-budgets.md](standards/performance-budgets.md)) |

HARD RULE: no hard cast (`as String`, `as int`, `as Map`, `as List`) on a value that came from the
network, a file or a database row; type it through json_serializable or an `is` check.
HARD RULE: a parsing failure never reaches a widget as an exception; it becomes an `Err` in the
repository and the UI renders the error surface.

## Mapping only in the repository

```dart
// lib/features/{{RESOURCES}}/data/dto/{{RESOURCE}}_dto.dart — mapper next to the DTO
extension {{RESOURCE_CLASS}}DtoMapper on {{RESOURCE_CLASS}}Dto {
  {{RESOURCE_CLASS}} toEntity() {
    if (lines.isEmpty) throw const FormatException('{{RESOURCE}}: no lines');
    return {{RESOURCE_CLASS}}(
      id: {{RESOURCE_CLASS}}Id(id),
      updatedAt: updatedAt.toUtc(),
      lines: lines.map((l) => l.toEntity()).toList(growable: false),
      status: switch (status) {
        .pending => .pending, .confirmed => .confirmed, .shipped => .shipped,
        .cancelled => .cancelled, .unknown => .unknown,
      },
      total: Money.minor(totalMinor ?? 0),
      note: note ?? '',
    );
  }
}
```

- Mappers are `toEntity()` on the DTO and `toDto()` on the entity (or `toRequestDto()` for writes),
  declared in `data/`. Drift rows map with `toEntity()` / `toRow()` in the same place.
- Mappers are total: unexpected input degrades to the entity's neutral value or throws
  `FormatException`; it never returns `null` for a non-nullable entity field.
- `snake_case`, envelope keys and server enum strings exist only inside `data/`.

HARD RULE: `toEntity()` / `toDto()` are called only inside `*_repository_impl.dart`; sources return
DTOs or rows, view models receive entities ([standards/repositories-and-caching.md](standards/repositories-and-caching.md)).

## Entities

```dart
// lib/features/{{RESOURCES}}/domain/entities/{{RESOURCE}}.dart
import 'package:freezed_annotation/freezed_annotation.dart';
part '{{RESOURCE}}.freezed.dart';

extension type const {{RESOURCE_CLASS}}Id(String value) {}
enum {{RESOURCE_CLASS}}Status { pending, confirmed, shipped, cancelled, unknown }

@freezed
abstract class {{RESOURCE_CLASS}} with _${{RESOURCE_CLASS}} {
  const factory {{RESOURCE_CLASS}}({
    required {{RESOURCE_CLASS}}Id id,
    required DateTime updatedAt,
    required {{RESOURCE_CLASS}}Status status,
    required List<{{RESOURCE_CLASS}}Line> lines,
    required Money total,
    @Default('') String note,
  }) = _{{RESOURCE_CLASS}};
}
```

- Entities are immutable: `const factory`, no setters, change via `copyWith` inside a view model or
  repository; collections are `toList(growable: false)`. Derived values (`isOpen`, `lineCount`) are
  getters behind a private constructor (`const {{RESOURCE_CLASS}}._();`), never stored fields.
- Small internal value types (a date range, a coordinate) are records or `extension type`s; freezed
  is for types with ≥ 3 fields or a union. `ApiEnvelope<T>` and `PagedResult<T>` are generic core
  types, not per-feature DTOs ([standards/networking.md](standards/networking.md)).

## Generated-file policy

- Commands (`build_runner build`, `watch`, the CI `--only-check` gate) are owned by [development/dev-workflow.md](development/dev-workflow.md);
  this doc owns the one `build.yaml` above (package root; `generate_for` filters keep builds under 2 min).
- `*.g.dart` and `*.freezed.dart` are committed, never hand-edited (build_runner 2.16.1 (2026-09) overwrites
  edits), excluded from coverage and lint ([standards/coding-style.md](standards/coding-style.md),
  [development/testing.md](development/testing.md)); `part` directives exist only for these files.
- A PR that changes a DTO ships the regenerated files in the same commit; CI's `--only-check` step is the proof.

HARD RULE: generated files are committed and regenerated by `--only-check` in CI; a hand edit under
`*.g.dart` / `*.freezed.dart` is a defect.

## Anti-patterns

- `json['x'] as String`, `as Map<String, dynamic>`, `as List<dynamic>` on server data.
- `DateTime.parse(json[` / `int.parse(json[` in a `fromJson`; `DateTime.now()` compared to a non-UTC value.
- `import '.../data/dto/` or `.toJson()` / `.fromJson(` under `presentation/` or `domain/`.
- `.when(` / `.map(` on a freezed union; `default:` on an enum switch that has `unknown`.
- `final` inside a freezed constructor parameter list; `@freezed class X` without `abstract`/`sealed`.
- `double` for money; `String` for an id that has an `extension type`.
- `toEntity()` called in a source, a view model or a widget.
- An edited `.g.dart`; a PR with a changed DTO and no regenerated files.

See also: [standards/repositories-and-caching.md](standards/repositories-and-caching.md) · [standards/networking.md](standards/networking.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/coding-style.md](standards/coding-style.md) · [architecture/project-structure.md](architecture/project-structure.md)
