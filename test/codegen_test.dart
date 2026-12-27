import 'package:jsonprobe/jsonprobe.dart';
import 'package:test/test.dart';

void main() {
  group('ModelGenerator', () {
    const inferrer = SchemaInferrer();
    const generator = ModelGenerator();

    final sampleSchema = inferrer.inferJsonl('''
{"user_id":1,"class":"vip","role":"admin","profile":{"homepage":"https://example.com"},"scores":[1,2]}
{"user_id":2,"class":"std","role":"member","profile":{"homepage":null},"scores":[3]}
{"user_id":3,"class":"std","role":"member","profile":{"homepage":"https://example.org"},"scores":[4]}
''');

    test('generates immutable Dart class with fromJson and toJson', () {
      final code = generator.generate(
        sampleSchema,
        rootName: 'user_record',
        target: CodegenTarget.dart,
      );
      expect(code, contains('final class UserRecord {'));
      expect(code, contains('final class UserRecordProfile {'));
      expect(code, contains('required this.userId,'));
      expect(code, contains('final String class_;'));
      expect(code, contains('final List<int> scores;'));
      expect(code, contains("json['user_id']"));
      expect(code, contains('factory UserRecord.fromJson'));
      expect(code, contains('Map<String, Object?> toJson()'));
    });

    test('generates TypeScript interfaces with literal enum unions', () {
      final code = generator.generate(
        sampleSchema,
        rootName: 'user_record',
        target: CodegenTarget.typescript,
      );
      expect(code, contains('export interface UserRecord {'));
      expect(code, contains('export interface UserRecordProfile {'));
      expect(code, contains('user_id: number;'));
      expect(code, contains("role: 'admin' | 'member';"));
      expect(code, contains('homepage: string | null;'));
      expect(code, contains('scores: number[];'));
    });

    test('produces deterministic output across repeated calls', () {
      final first = generator.generate(
        sampleSchema,
        rootName: 'Account',
        target: CodegenTarget.dart,
      );
      final second = generator.generate(
        sampleSchema,
        rootName: 'Account',
        target: CodegenTarget.dart,
      );
      expect(first, equals(second));
    });
  });
}
