# jsonprobe

Zero-dependency Dart 3.3+ CLI and library for **JSON/JSONL schema inference**, **structural schema diffing** (breaking vs non-breaking changes), **lightweight JSONPath extraction**, and **Dart & TypeScript model stub code generation**.

> **Verification Status:** `NOT EXECUTED LOCALLY (Dart SDK unavailable — CI-pending)`. All source, test, and workflow files were authored and hand-audited carefully; execution of `dart analyze`, `dart format`, and `dart test` will occur in GitHub Actions CI.

## Features

- **Schema Inference (`infer`):**
  - Detects types (`null`, `boolean`, `integer`, `number`, `string`, `array`, `object`), nullability, and required vs optional object keys.
  - Detects heuristic string formats: `iso-date`, `iso-datetime`, `url`, `email`, and `uuid`.
  - Tracks numeric ranges (`min`/`max`), string lengths (`minLength`/`maxLength`), and bounded enum candidates.
  - Supports single JSON documents and newline-delimited JSONL/NDJSON streams.
- **Structural Schema Diffing (`diff`):**
  - Compares two JSON/JSONL files directly, or previously saved schema JSON files (`--schemas`).
  - Classifies changes as `breaking`, `non-breaking`, or `info`.
  - Returns exit code `1` when `--fail-on-breaking` is enabled.
- **Lightweight JSONPath Extraction (`query`):**
  - Supports root (`$`), dot property access (`$.user.email`), quoted bracket keys (`$['first-name']`), array indexes (`$.items[0]`), wildcards (`[*]`), and recursive descent (`$..id`).
- **Model Code Generation (`codegen`):**
  - Emits immutable Dart 3 `final class` stubs with `fromJson`/`toJson` and keyword-safe identifiers.
  - Emits TypeScript `export interface` stubs with optional `?`, `| null`, nested interfaces, and string-literal union types.
- **Zero Runtime Dependencies:** Uses only `dart:convert` and `dart:io`.

## Diff Classification Contract

| Change | Severity |
| --- | --- |
| Property removed | `breaking` |
| Required property added | `breaking` |
| Optional property became required | `breaking` |
| Field became nullable | `breaking` |
| Type removed / incompatible type added | `breaking` |
| String format removed | `breaking` |
| Enum candidate removed | `breaking` |
| Optional property added | `non-breaking` |
| Required property became optional | `non-breaking` |
| Field became non-nullable | `non-breaking` |
| `integer` widened to `number` | `non-breaking` |
| String format added | `non-breaking` |
| Enum candidate added | `non-breaking` |
| Numeric `min`/`max` shifted | `info` |

## Usage

```bash
# Install dev dependencies and run tests (requires Dart 3.3+)
dart pub get
dart analyze --fatal-infos
dart test

# Infer schema from JSONL
dart run bin/jsonprobe.dart infer examples/users_v1.jsonl --format markdown

# Diff two dataset versions and fail CI on breaking changes
dart run bin/jsonprobe.dart diff examples/users_v1.jsonl examples/users_v2.jsonl --fail-on-breaking

# Extract fields with JSONPath
dart run bin/jsonprobe.dart query examples/users_v1.jsonl '$.address.city'

# Generate Dart or TypeScript model stubs
dart run bin/jsonprobe.dart codegen examples/users_v1.jsonl --lang dart --name UserRecord
dart run bin/jsonprobe.dart codegen examples/users_v1.jsonl --lang ts --name UserRecord
```

## Library API

```dart
import 'package:jsonprobe/jsonprobe.dart';

void main() {
  const inferrer = SchemaInferrer();
  final v1 = inferrer.inferJsonl('{"id":1,"role":"admin"}\n{"id":2,"role":"admin"}');
  final v2 = inferrer.inferJsonl('{"id":1,"role":"admin","tier":"pro"}\n{"id":2,"role":"admin"}');

  final diff = const SchemaDiffer().diff(v1, v2);
  print(diff.hasBreaking); // false

  final ts = const ModelGenerator().generate(
    v2,
    rootName: 'User',
    target: CodegenTarget.typescript,
  );
  print(ts);
}
```

## Project Layout

```text
bin/jsonprobe.dart          CLI entrypoint
lib/jsonprobe.dart          Public library exports
lib/src/
  schema_node.dart          SchemaType, StringFormat, immutable SchemaNode
  inferrer.dart             JSON/JSONL inference & format detectors
  differ.dart               Breaking vs non-breaking structural schema diff
  path_query.dart           Lightweight JSONPath parser & evaluator
  codegen.dart              Dart & TypeScript model stub generator
  reporter.dart             terminal, json, and markdown formatters
  cli.dart                  Argument parsing & subcommand dispatch
test/                       Unit tests for inferrer, differ, path_query, codegen
examples/                   users_v1.jsonl and users_v2.jsonl fixtures
```

## License

MIT — Copyright (c) 2026 S. M. Mohiuddin Khan Shiam. See [LICENSE](LICENSE).
