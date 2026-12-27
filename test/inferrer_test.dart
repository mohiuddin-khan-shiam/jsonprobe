import 'package:jsonprobe/jsonprobe.dart';
import 'package:test/test.dart';

void main() {
  group('SchemaInferrer', () {
    const inferrer = SchemaInferrer();

    test('infers scalar types, nullability, ranges, and enums from JSONL', () {
      const sample = '''
{"id":"11111111-1111-4111-8111-111111111111","email":"a@example.com","role":"admin","age":30,"bio":"hi","phone":null}
{"id":"22222222-2222-4222-8222-222222222222","email":"b@example.com","role":"member","age":24,"phone":"+1-555-0100"}
{"id":"33333333-3333-4333-8333-333333333333","email":"c@example.com","role":"member","age":41,"phone":null}
''';

      final schema = inferrer.inferJsonl(sample);
      expect(schema.seenCount, equals(3));
      expect(schema.types, equals(<SchemaType>{SchemaType.object}));
      expect(
        schema.requiredProperties,
        containsAll(<String>['id', 'email', 'role', 'age', 'phone']),
      );
      expect(schema.requiredProperties, isNot(contains('bio')));

      expect(
        schema.properties['id']!.formats,
        equals(<StringFormat>{StringFormat.uuid}),
      );
      expect(
        schema.properties['email']!.formats,
        equals(<StringFormat>{StringFormat.email}),
      );
      expect(schema.properties['role']!.enumCandidates,
          equals(<Object?>['admin', 'member']));
      expect(schema.properties['age']!.minNumber, equals(24));
      expect(schema.properties['age']!.maxNumber, equals(41));
      expect(schema.properties['phone']!.nullable, isTrue);
      expect(
        schema.properties['phone']!.types,
        equals(<SchemaType>{SchemaType.string}),
      );
    });

    test('detects iso-date, iso-datetime, and url formats strictly', () {
      expect(
        SchemaInferrer.detectStringFormats('2026-03-14'),
        contains(StringFormat.isoDate),
      );
      expect(
        SchemaInferrer.detectStringFormats('2026-13-40'),
        isNot(contains(StringFormat.isoDate)),
      );
      expect(
        SchemaInferrer.detectStringFormats('2026-03-14T10:20:30Z'),
        contains(StringFormat.isoDateTime),
      );
      expect(
        SchemaInferrer.detectStringFormats('https://example.com/docs'),
        contains(StringFormat.url),
      );
      expect(
        SchemaInferrer.detectStringFormats('not-a-url'),
        isEmpty,
      );
    });

    test('stops tracking enum candidates past maxEnumValues', () {
      const strictInferrer = SchemaInferrer(
        options: InferenceOptions(maxEnumValues: 2, minEnumObservations: 2),
      );
      final schema = strictInferrer.inferSamples(<Object?>[
        <String, Object?>{'tag': 'a'},
        <String, Object?>{'tag': 'b'},
        <String, Object?>{'tag': 'c'},
        <String, Object?>{'tag': 'a'},
      ]);
      expect(schema.properties['tag']!.enumCandidates, isEmpty);
    });

    test('round-trips SchemaNode through toJson and fromJson', () {
      final original = inferrer.inferJson(
        '{"created":"2026-01-01","score":9.5,"tags":["x","y"]}',
      );
      final restored = SchemaNode.fromJson(original.toJson());
      expect(restored.requiredProperties, equals(original.requiredProperties));
      expect(
        restored.properties['created']!.formats,
        equals(<StringFormat>{StringFormat.isoDate}),
      );
      expect(restored.properties['score']!.minNumber, equals(9.5));
      expect(
        restored.properties['tags']!.items!.types,
        equals(<SchemaType>{SchemaType.string}),
      );
    });

    test('throws FormatException with line number for invalid JSONL', () {
      expect(
        () => inferrer.inferJsonl('{"ok":true}\n{broken}\n'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('line 2'),
          ),
        ),
      );
    });
  });
}
