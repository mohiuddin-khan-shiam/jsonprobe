# Changelog

All notable changes to `jsonprobe` will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-27

### Added
- Zero-dependency Dart 3.3+ library and CLI (`infer`, `diff`, `query`, `codegen`).
- JSON/JSONL schema inference with nullability, requiredness, numeric/string ranges, enum candidates, and heuristic string formats (`iso-date`, `iso-datetime`, `url`, `email`, `uuid`).
- Structural schema diff engine classifying `breaking`, `non-breaking`, and `info` changes, plus `--fail-on-breaking` and `--schemas` support.
- Lightweight JSONPath selector (`$`, dot access, quoted bracket keys, array indexes, wildcards, recursive descent).
- Deterministic Dart (`final class` + `fromJson`/`toJson`) and TypeScript (`export interface` + literal unions) code generator.
- Unit test suite, example JSONL fixtures, and GitHub Actions CI/maintenance workflows.
