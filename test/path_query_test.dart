import 'dart:convert';

import 'package:jsonprobe/jsonprobe.dart';
import 'package:test/test.dart';

void main() {
  group('PathQuery', () {
    final Object? fixture = jsonDecode('''
{
  "org": "acme",
  "first-name": "Ada",
  "users": [
    {"id": 1, "email": "ada@example.com", "tags": ["ml", "math"]},
    {"id": 2, "email": "grace@example.com", "tags": ["compilers"]}
  ],
  "meta": {
    "owner": {"id": 99}
  }
}
''');

    test('selects top-level and quoted bracket keys', () {
      expect(PathQuery.select(fixture, r'$.org'), equals(<Object?>['acme']));
      expect(
        PathQuery.select(fixture, r"$['first-name']"),
        equals(<Object?>['Ada']),
      );
    });

    test('selects array indexes and wildcards', () {
      expect(
        PathQuery.select(fixture, r'$.users[1].email'),
        equals(<Object?>['grace@example.com']),
      );
      expect(
        PathQuery.select(fixture, r'$.users[*].email'),
        equals(<Object?>['ada@example.com', 'grace@example.com']),
      );
      expect(
        PathQuery.select(fixture, r'$.users[*].tags[*]'),
        equals(<Object?>['ml', 'math', 'compilers']),
      );
    });

    test('supports recursive descent', () {
      expect(
        PathQuery.select(fixture, r'$..id'),
        equals(<Object?>[1, 2, 99]),
      );
    });

    test('returns empty list for missing path', () {
      expect(PathQuery.select(fixture, r'$.users[9].email'), isEmpty);
      expect(PathQuery.select(fixture, r'$.does.not.exist'), isEmpty);
    });

    test('throws FormatException on invalid syntax', () {
      expect(() => PathQuery.select(fixture, ''), throwsFormatException);
      expect(
          () => PathQuery.select(fixture, r'$.users['), throwsFormatException);
      expect(
        () => PathQuery.select(fixture, r'$.users[-1]'),
        throwsFormatException,
      );
      expect(() => PathQuery.select(fixture, r'$.'), throwsFormatException);
    });
  });
}
