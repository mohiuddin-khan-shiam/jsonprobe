# Contributing to jsonprobe

Thank you for your interest in contributing to `jsonprobe`!

## Guidelines

1. Keep runtime dependencies at zero — rely only on Dart core libraries.
2. Target Dart `^3.3.0` with strict analyzer rules enabled (`strict-casts`, `strict-inference`, `strict-raw-types`).
3. Format code with `dart format .` and keep `dart analyze --fatal-infos` clean.
4. Add unit tests under `test/` for any new inference, diff, query, or codegen behavior.
5. Run `dart test` before opening a pull request.

## Pull Requests

- Keep changes focused and describe the motivation clearly.
- Note whether schema diff severity classifications change, as downstream CI pipelines rely on them.
