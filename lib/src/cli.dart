import 'dart:convert';
import 'dart:io';

import 'codegen.dart';
import 'differ.dart';
import 'inferrer.dart';
import 'path_query.dart';
import 'reporter.dart';
import 'schema_node.dart';

/// Current package version string.
const String jsonprobeVersion = '0.1.0';

/// Usage text displayed for `--help` and invalid invocations.
const String jsonprobeUsage = '''
jsonprobe $jsonprobeVersion — JSON/JSONL schema inference, diff & codegen CLI

Usage:
  jsonprobe infer <file> [--format terminal|json|markdown] [--jsonl]
                         [--max-enum N] [--no-formats]
  jsonprobe diff <base> <candidate> [--format terminal|json|markdown]
                         [--fail-on-breaking] [--jsonl] [--schemas]
  jsonprobe query <file> <jsonpath> [--jsonl] [--format terminal|json]
  jsonprobe codegen <file> --lang dart|ts [--name Root] [--output path]
                         [--jsonl]
  jsonprobe --version
  jsonprobe --help

Exit codes:
  0  Success
  1  Breaking changes found (with --fail-on-breaking)
  2  Usage error, missing file, or invalid input
''';

/// Entry point for the `jsonprobe` CLI. Returns a POSIX exit code.
Future<int> runCli(
  List<String> args, {
  IOSink? out,
  IOSink? err,
}) async {
  final output = out ?? stdout;
  final error = err ?? stderr;

  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    output.write(jsonprobeUsage);
    return args.isEmpty ? 2 : 0;
  }

  if (args.first == '--version' || args.first == '-v') {
    output.writeln('jsonprobe $jsonprobeVersion');
    return 0;
  }

  final command = args.first;
  final rest = args.sublist(1);

  try {
    switch (command) {
      case 'infer':
        return await _cmdInfer(rest, output, error);
      case 'diff':
        return await _cmdDiff(rest, output, error);
      case 'query':
        return await _cmdQuery(rest, output, error);
      case 'codegen':
        return await _cmdCodegen(rest, output, error);
      default:
        error.writeln('Unknown command: $command');
        error.write(jsonprobeUsage);
        return 2;
    }
  } on FormatException catch (e) {
    error.writeln('Input error: ${e.message}');
    return 2;
  } on FileSystemException catch (e) {
    error.writeln('File error: ${e.message} (${e.path ?? ''})');
    return 2;
  }
}

Future<int> _cmdInfer(List<String> args, IOSink out, IOSink err) async {
  final parsed = _parseArgs(args, flags: const <String>{'jsonl', 'no-formats'});
  if (parsed.positionals.length != 1) {
    err.writeln('Usage: jsonprobe infer <file> [options]');
    return 2;
  }

  final path = parsed.positionals.first;
  final format = OutputFormat.parse(parsed.options['format'] ?? 'terminal');
  final isJsonl = parsed.flags.contains('jsonl') || _looksLikeJsonl(path);
  final maxEnumRaw = parsed.options['max-enum'];
  final maxEnum = maxEnumRaw == null ? 10 : int.tryParse(maxEnumRaw);
  if (maxEnum == null || maxEnum < 1) {
    err.writeln('--max-enum must be a positive integer.');
    return 2;
  }

  final content = await File(path).readAsString();
  final inferrer = SchemaInferrer(
    options: InferenceOptions(
      maxEnumValues: maxEnum,
      detectFormats: !parsed.flags.contains('no-formats'),
    ),
  );
  final schema = inferrer.inferText(content, isJsonl: isJsonl);
  out.write(const ReportFormatter().formatSchema(schema, format));
  return 0;
}

Future<int> _cmdDiff(List<String> args, IOSink out, IOSink err) async {
  final parsed = _parseArgs(
    args,
    flags: const <String>{'jsonl', 'fail-on-breaking', 'schemas'},
  );
  if (parsed.positionals.length != 2) {
    err.writeln('Usage: jsonprobe diff <base> <candidate> [options]');
    return 2;
  }

  final basePath = parsed.positionals[0];
  final candPath = parsed.positionals[1];
  final format = OutputFormat.parse(parsed.options['format'] ?? 'terminal');
  final schemasMode = parsed.flags.contains('schemas');

  final baseText = await File(basePath).readAsString();
  final candText = await File(candPath).readAsString();

  final SchemaNode baseSchema;
  final SchemaNode candSchema;
  if (schemasMode) {
    final Object? baseJson = jsonDecode(baseText);
    final Object? candJson = jsonDecode(candText);
    if (baseJson is! Map<String, Object?> ||
        candJson is! Map<String, Object?>) {
      throw const FormatException('Schema files must contain JSON objects.');
    }
    baseSchema = SchemaNode.fromJson(baseJson);
    candSchema = SchemaNode.fromJson(candJson);
  } else {
    final forceJsonl = parsed.flags.contains('jsonl');
    const inferrer = SchemaInferrer();
    baseSchema = inferrer.inferText(
      baseText,
      isJsonl: forceJsonl || _looksLikeJsonl(basePath),
    );
    candSchema = inferrer.inferText(
      candText,
      isJsonl: forceJsonl || _looksLikeJsonl(candPath),
    );
  }

  final diff = const SchemaDiffer().diff(baseSchema, candSchema);
  out.write(const ReportFormatter().formatDiff(diff, format));

  if (parsed.flags.contains('fail-on-breaking') && diff.hasBreaking) {
    return 1;
  }
  return 0;
}

Future<int> _cmdQuery(List<String> args, IOSink out, IOSink err) async {
  final parsed = _parseArgs(args, flags: const <String>{'jsonl'});
  if (parsed.positionals.length != 2) {
    err.writeln('Usage: jsonprobe query <file> <jsonpath> [options]');
    return 2;
  }

  final path = parsed.positionals[0];
  final expression = parsed.positionals[1];
  final format = OutputFormat.parse(parsed.options['format'] ?? 'terminal');
  final isJsonl = parsed.flags.contains('jsonl') || _looksLikeJsonl(path);
  final content = await File(path).readAsString();

  final matches = <Object?>[];
  if (isJsonl) {
    final records = SchemaInferrer.parseJsonl(content);
    for (final record in records) {
      matches.addAll(PathQuery.select(record, expression));
    }
  } else {
    final Object? decoded = jsonDecode(content);
    matches.addAll(PathQuery.select(decoded, expression));
  }

  out.write(const ReportFormatter().formatQueryResults(matches, format));
  return 0;
}

Future<int> _cmdCodegen(List<String> args, IOSink out, IOSink err) async {
  final parsed = _parseArgs(args, flags: const <String>{'jsonl'});
  if (parsed.positionals.length != 1) {
    err.writeln('Usage: jsonprobe codegen <file> --lang dart|ts [options]');
    return 2;
  }

  final langRaw = parsed.options['lang'];
  if (langRaw == null) {
    err.writeln('Missing required option: --lang dart|ts');
    return 2;
  }

  final path = parsed.positionals.first;
  final target = CodegenTarget.parse(langRaw);
  final rootName = parsed.options['name'] ?? 'RootModel';
  final outputPath = parsed.options['output'];
  final isJsonl = parsed.flags.contains('jsonl') || _looksLikeJsonl(path);
  final content = await File(path).readAsString();

  final schema = const SchemaInferrer().inferText(content, isJsonl: isJsonl);
  final generated = const ModelGenerator().generate(
    schema,
    rootName: rootName,
    target: target,
  );

  if (outputPath != null) {
    await File(outputPath).writeAsString(generated);
  } else {
    out.write(generated);
  }
  return 0;
}

bool _looksLikeJsonl(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.jsonl') || lower.endsWith('.ndjson');
}

_ParsedArgs _parseArgs(List<String> args, {required Set<String> flags}) {
  final positionals = <String>[];
  final parsedFlags = <String>{};
  final options = <String, String>{};

  for (var i = 0; i < args.length; i++) {
    final token = args[i];
    if (!token.startsWith('--')) {
      positionals.add(token);
      continue;
    }
    final name = token.substring(2);
    final eqIndex = name.indexOf('=');
    if (eqIndex >= 0) {
      final key = name.substring(0, eqIndex);
      final value = name.substring(eqIndex + 1);
      if (flags.contains(key)) {
        throw FormatException('Flag --$key does not accept a value.');
      }
      options[key] = value;
      continue;
    }
    if (flags.contains(name)) {
      parsedFlags.add(name);
      continue;
    }
    if (i + 1 >= args.length) {
      throw FormatException('Missing value for option --$name.');
    }
    options[name] = args[++i];
  }

  return _ParsedArgs(positionals, parsedFlags, options);
}

class _ParsedArgs {
  const _ParsedArgs(this.positionals, this.flags, this.options);

  final List<String> positionals;
  final Set<String> flags;
  final Map<String, String> options;
}
