/// Lightweight JSONPath selector supporting dot access, quoted bracket keys,
/// array indexes, wildcards (`[*]`), and recursive descent (`..key`).
class PathQuery {
  const PathQuery._();

  /// Evaluates [expression] against [root] and returns all matched values.
  static List<Object?> select(Object? root, String expression) {
    final segments = _parse(expression);
    var current = <Object?>[root];
    for (final segment in segments) {
      final next = <Object?>[];
      for (final node in current) {
        switch (segment) {
          case _PropertySegment(:final name):
            if (node is Map<Object?, Object?> && node.containsKey(name)) {
              next.add(node[name]);
            }
          case _IndexSegment(:final index):
            if (node is List<Object?> && index >= 0 && index < node.length) {
              next.add(node[index]);
            }
          case _WildcardSegment():
            if (node is List<Object?>) {
              next.addAll(node);
            } else if (node is Map<Object?, Object?>) {
              next.addAll(node.values);
            }
          case _RecursiveSegment(:final name):
            _collectRecursive(node, name, next);
        }
      }
      current = next;
    }
    return current;
  }

  static void _collectRecursive(
    Object? node,
    String targetKey,
    List<Object?> out,
  ) {
    if (node is Map<Object?, Object?>) {
      if (node.containsKey(targetKey)) {
        out.add(node[targetKey]);
      }
      for (final value in node.values) {
        _collectRecursive(value, targetKey, out);
      }
    } else if (node is List<Object?>) {
      for (final item in node) {
        _collectRecursive(item, targetKey, out);
      }
    }
  }

  static List<_PathSegment> _parse(String expression) {
    final trimmed = expression.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('JSONPath expression must not be empty.');
    }

    var index = 0;
    if (trimmed.startsWith(r'$')) {
      index = 1;
    } else if (!trimmed.startsWith('.') && !trimmed.startsWith('[')) {
      // Allow shorthand paths like `user.email`.
    }

    final segments = <_PathSegment>[];
    while (index < trimmed.length) {
      final ch = trimmed[index];

      if (ch == '.') {
        if (index + 1 < trimmed.length && trimmed[index + 1] == '.') {
          index += 2;
          final name = _readIdentifier(trimmed, index);
          if (name.isEmpty) {
            throw FormatException(
              'Expected property name after ".." at position $index.',
            );
          }
          segments.add(_RecursiveSegment(name));
          index += name.length;
          continue;
        }
        index++;
        if (index >= trimmed.length) {
          throw const FormatException('Unexpected trailing "." in JSONPath.');
        }
        if (trimmed[index] == '*') {
          segments.add(const _WildcardSegment());
          index++;
          continue;
        }
        final name = _readIdentifier(trimmed, index);
        if (name.isEmpty) {
          throw FormatException(
            'Expected property name after "." at position $index.',
          );
        }
        segments.add(_PropertySegment(name));
        index += name.length;
        continue;
      }

      if (ch == '[') {
        index++;
        final close = _findClosingBracket(trimmed, index);
        if (close < 0) {
          throw FormatException(
            'Unclosed "[" bracket in JSONPath starting at position '
            '${index - 1}.',
          );
        }
        final inner = trimmed.substring(index, close).trim();
        if (inner == '*') {
          segments.add(const _WildcardSegment());
        } else if ((inner.startsWith("'") && inner.endsWith("'")) ||
            (inner.startsWith('"') && inner.endsWith('"'))) {
          if (inner.length < 2) {
            throw FormatException('Invalid quoted key at position $index.');
          }
          segments.add(_PropertySegment(inner.substring(1, inner.length - 1)));
        } else {
          final parsedIndex = int.tryParse(inner);
          if (parsedIndex == null || parsedIndex < 0) {
            throw FormatException(
              'Invalid array index "$inner" at position $index.',
            );
          }
          segments.add(_IndexSegment(parsedIndex));
        }
        index = close + 1;
        continue;
      }

      if (index == 0) {
        final name = _readIdentifier(trimmed, index);
        if (name.isEmpty) {
          throw FormatException(
            'Unexpected character "$ch" at position $index.',
          );
        }
        segments.add(_PropertySegment(name));
        index += name.length;
        continue;
      }

      throw FormatException(
        'Unexpected character "$ch" at position $index in JSONPath.',
      );
    }

    return segments;
  }

  static int _findClosingBracket(String input, int start) {
    String? quote;
    for (var i = start; i < input.length; i++) {
      final ch = input[i];
      if (quote != null) {
        if (ch == quote && input[i - 1] != r'\') {
          quote = null;
        }
      } else if (ch == "'" || ch == '"') {
        quote = ch;
      } else if (ch == ']') {
        return i;
      }
    }
    return -1;
  }

  static String _readIdentifier(String input, int start) {
    var i = start;
    while (i < input.length) {
      final ch = input[i];
      if (ch == '.' || ch == '[' || ch == ']') {
        break;
      }
      i++;
    }
    return input.substring(start, i);
  }
}

sealed class _PathSegment {
  const _PathSegment();
}

final class _PropertySegment extends _PathSegment {
  const _PropertySegment(this.name);
  final String name;
}

final class _IndexSegment extends _PathSegment {
  const _IndexSegment(this.index);
  final int index;
}

final class _WildcardSegment extends _PathSegment {
  const _WildcardSegment();
}

final class _RecursiveSegment extends _PathSegment {
  const _RecursiveSegment(this.name);
  final String name;
}
