import 'dart:convert';

import 'differ.dart';
import 'schema_node.dart';

/// Supported output report formats.
enum OutputFormat {
  terminal,
  json,
  markdown;

  /// Parses a CLI format flag (`terminal`, `json`, `markdown`).
  static OutputFormat parse(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'terminal':
      case 'text':
        return OutputFormat.terminal;
      case 'json':
        return OutputFormat.json;
      case 'markdown':
      case 'md':
        return OutputFormat.markdown;
      default:
        throw FormatException('Unsupported output format: $raw');
    }
  }
}

/// Formats schema inference, schema diff, and path query results.
class ReportFormatter {
  const ReportFormatter();

  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  /// Formats an inferred [SchemaNode].
  String formatSchema(SchemaNode schema, OutputFormat format) {
    switch (format) {
      case OutputFormat.json:
        return '${_prettyJson.convert(schema.toJson())}\n';
      case OutputFormat.markdown:
        return _formatSchemaMarkdown(schema);
      case OutputFormat.terminal:
        return _formatSchemaTerminal(schema);
    }
  }

  /// Formats a [SchemaDiff].
  String formatDiff(SchemaDiff diff, OutputFormat format) {
    switch (format) {
      case OutputFormat.json:
        return '${_prettyJson.convert(diff.toJson())}\n';
      case OutputFormat.markdown:
        return _formatDiffMarkdown(diff);
      case OutputFormat.terminal:
        return _formatDiffTerminal(diff);
    }
  }

  /// Formats values returned by a JSONPath query.
  String formatQueryResults(List<Object?> matches, OutputFormat format) {
    if (format == OutputFormat.json) {
      return '${_prettyJson.convert(matches)}\n';
    }
    if (matches.isEmpty) {
      return '(no matches)\n';
    }
    final buffer = StringBuffer();
    for (final match in matches) {
      if (match is String) {
        buffer.writeln(match);
      } else {
        buffer.writeln(jsonEncode(match));
      }
    }
    return buffer.toString();
  }

  String _formatSchemaTerminal(SchemaNode root) {
    final buffer = StringBuffer();
    buffer.writeln('Inferred schema (${root.seenCount} sample(s))');
    _writeNodeTree(buffer, root, r'$', requiredFlag: true, indent: 0);
    return buffer.toString();
  }

  void _writeNodeTree(
    StringBuffer buffer,
    SchemaNode node,
    String label, {
    required bool requiredFlag,
    required int indent,
  }) {
    final pad = '  ' * indent;
    final types = node.types.map((t) => t.wireName).toList()..sort();
    final meta = <String>[];
    if (node.nullable) {
      meta.add('nullable');
    }
    if (!requiredFlag) {
      meta.add('optional');
    }
    if (node.formats.isNotEmpty) {
      final fmts = node.formats.map((f) => f.wireName).toList()..sort();
      meta.add('format=${fmts.join('|')}');
    }
    if (node.minNumber != null && node.maxNumber != null) {
      meta.add('range=${node.minNumber}..${node.maxNumber}');
    }
    if (node.enumCandidates.isNotEmpty) {
      meta.add('enum=${jsonEncode(node.enumCandidates)}');
    }
    final suffix = meta.isEmpty ? '' : ' [${meta.join(', ')}]';
    buffer.writeln('$pad$label: ${types.join(' | ')}$suffix');

    final propKeys = node.properties.keys.toList()..sort();
    for (final key in propKeys) {
      _writeNodeTree(
        buffer,
        node.properties[key]!,
        key,
        requiredFlag: node.requiredProperties.contains(key),
        indent: indent + 1,
      );
    }
    if (node.items != null) {
      _writeNodeTree(
        buffer,
        node.items!,
        '[*]',
        requiredFlag: true,
        indent: indent + 1,
      );
    }
  }

  String _formatSchemaMarkdown(SchemaNode root) {
    final buffer = StringBuffer();
    buffer.writeln('# Inferred Schema');
    buffer.writeln();
    buffer.writeln('Samples observed: **${root.seenCount}**');
    buffer.writeln();
    buffer.writeln('| Path | Types | Required | Nullable | Details |');
    buffer.writeln('| --- | --- | --- | --- | --- |');
    _writeMarkdownRows(buffer, root, r'$', requiredFlag: true);
    return buffer.toString();
  }

  void _writeMarkdownRows(
    StringBuffer buffer,
    SchemaNode node,
    String path, {
    required bool requiredFlag,
  }) {
    final types = node.types.map((t) => t.wireName).toList()..sort();
    final details = <String>[];
    if (node.formats.isNotEmpty) {
      final fmts = node.formats.map((f) => f.wireName).toList()..sort();
      details.add('format: ${fmts.join(', ')}');
    }
    if (node.minNumber != null && node.maxNumber != null) {
      details.add('range: ${node.minNumber}..${node.maxNumber}');
    }
    if (node.enumCandidates.isNotEmpty) {
      details.add('enum: ${jsonEncode(node.enumCandidates)}');
    }
    buffer.writeln(
      '| `$path` | `${types.join(' \\| ')}` | '
      '${requiredFlag ? 'yes' : 'no'} | '
      '${node.nullable ? 'yes' : 'no'} | '
      '${details.isEmpty ? '-' : details.join('; ')} |',
    );
    final propKeys = node.properties.keys.toList()..sort();
    for (final key in propKeys) {
      _writeMarkdownRows(
        buffer,
        node.properties[key]!,
        '$path.$key',
        requiredFlag: node.requiredProperties.contains(key),
      );
    }
    if (node.items != null) {
      _writeMarkdownRows(buffer, node.items!, '$path[*]', requiredFlag: true);
    }
  }

  String _formatDiffTerminal(SchemaDiff diff) {
    if (diff.changes.isEmpty) {
      return 'No schema changes detected.\n';
    }
    final buffer = StringBuffer();
    buffer.writeln(
      'Schema diff: ${diff.breakingChanges.length} breaking, '
      '${diff.nonBreakingChanges.length} non-breaking, '
      '${diff.infoChanges.length} info',
    );
    for (final change in diff.changes) {
      final tag = change.severity.wireName.toUpperCase();
      buffer.writeln('[$tag] ${change.path}: ${change.message}');
    }
    return buffer.toString();
  }

  String _formatDiffMarkdown(SchemaDiff diff) {
    final buffer = StringBuffer();
    buffer.writeln('# Schema Diff Report');
    buffer.writeln();
    if (diff.changes.isEmpty) {
      buffer.writeln('No schema changes detected.');
      return buffer.toString();
    }
    buffer.writeln(
      '- Breaking: **${diff.breakingChanges.length}**\n'
      '- Non-breaking: **${diff.nonBreakingChanges.length}**\n'
      '- Info: **${diff.infoChanges.length}**',
    );
    buffer.writeln();
    buffer.writeln('| Severity | Path | Kind | Message |');
    buffer.writeln('| --- | --- | --- | --- |');
    for (final c in diff.changes) {
      buffer.writeln(
        '| ${c.severity.wireName} | `${c.path}` | '
        '`${c.kind.wireName}` | ${c.message} |',
      );
    }
    return buffer.toString();
  }
}
