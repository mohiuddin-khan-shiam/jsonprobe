import 'package:jsonprobe/jsonprobe.dart';
import 'package:test/test.dart';

void main() {
  group('SchemaDiffer', () {
    const inferrer = SchemaInferrer();
    const differ = SchemaDiffer();

    test('reports no changes for identical schemas', () {
      final schema = inferrer.inferJson('{"id":1,"name":"Ada"}');
      final diff = differ.diff(schema, schema);
      expect(diff.changes, isEmpty);
      expect(diff.hasBreaking, isFalse);
    });

    test('classifies optional addition and widening as non-breaking', () {
      final base =
          inferrer.inferJsonl('{"id":1,"score":10}\n{"id":2,"score":20}');
      final cand = inferrer.inferJsonl(
        '{"id":1,"score":10.5,"tier":"pro"}\n{"id":2,"score":20.0}',
      );
      final diff = differ.diff(base, cand);
      expect(diff.hasBreaking, isFalse);
      expect(
        diff.nonBreakingChanges.map((c) => c.kind),
        containsAll(<ChangeKind>[
          ChangeKind.fieldAdded,
          ChangeKind.typeAdded,
        ]),
      );
    });

    test('classifies removal, required addition, and nullability as breaking',
        () {
      final base = inferrer.inferJsonl(
        '{"id":1,"name":"Ada","role":"admin"}\n'
        '{"id":2,"name":"Grace","role":"member"}',
      );
      final cand = inferrer.inferJsonl(
        '{"id":1,"email":"a@example.com","role":"owner","extra":true}\n'
        '{"id":2,"email":null,"role":"member","extra":false}',
      );
      final diff = differ.diff(base, cand);
      expect(diff.hasBreaking, isTrue);
      final breakingKinds = diff.breakingChanges.map((c) => c.kind).toSet();
      expect(
        breakingKinds,
        containsAll(<ChangeKind>[
          ChangeKind.fieldRemoved,
          ChangeKind.fieldAdded,
        ]),
      );
    });

    test('detects enum value removal as breaking and addition as non-breaking',
        () {
      final base = inferrer.inferJsonl(
        '{"status":"open"}\n{"status":"open"}\n{"status":"closed"}',
      );
      final cand = inferrer.inferJsonl(
        '{"status":"open"}\n{"status":"open"}\n{"status":"pending"}',
      );
      final diff = differ.diff(base, cand);
      expect(
        diff.breakingChanges.any((c) => c.kind == ChangeKind.enumValueRemoved),
        isTrue,
      );
      expect(
        diff.nonBreakingChanges.any((c) => c.kind == ChangeKind.enumValueAdded),
        isTrue,
      );
    });

    test('detects becameNullable on existing field as breaking', () {
      final base = inferrer.inferJson('{"email":"a@example.com"}');
      final cand = inferrer.inferJsonl(
        '{"email":"a@example.com"}\n{"email":null}',
      );
      final diff = differ.diff(base, cand);
      expect(
        diff.breakingChanges.any((c) => c.kind == ChangeKind.becameNullable),
        isTrue,
      );
    });
  });
}
