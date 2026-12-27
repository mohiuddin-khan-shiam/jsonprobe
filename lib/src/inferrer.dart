import 'dart:convert';

import 'schema_node.dart';

/// Configuration options controlling schema inference behavior.
class InferenceOptions {
  const InferenceOptions({
    this.maxEnumValues = 10,
    this.minEnumObservations = 2,
    this.detectFormats = true,
  });

  /// Maximum distinct scalar values tracked as enum candidates.
  final int maxEnumValues;

  /// Minimum non-null observations before emitting enum candidates.
  final int minEnumObservations;

  /// Whether to run heuristic string format detectors.
  final bool detectFormats;
}

/// Infers a [SchemaNode] from JSON documents, JSONL streams, or Dart values.
class SchemaInferrer {
  const SchemaInferrer({this.options = const InferenceOptions()});

  /// Active inference configuration.
  final InferenceOptions options;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _isoDateTimePattern = RegExp(
    r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}'
    r'(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$',
  );
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _urlPattern = RegExp(
    r'^https?://[^\s/$.?#][^\s]*$',
    caseSensitive: false,
  );

  /// Infers a schema from an iterable of decoded JSON values.
  SchemaNode inferSamples(Iterable<Object?> samples) {
    final builder = _NodeBuilder(options);
    var count = 0;
    for (final sample in samples) {
      builder.observe(sample);
      count++;
    }
    if (count == 0) {
      return SchemaNode(types: const <SchemaType>{SchemaType.unknown});
    }
    return builder.build();
  }

  /// Parses a single JSON document and infers its schema.
  SchemaNode inferJson(String source) {
    final Object? decoded = jsonDecode(source);
    return inferSamples(<Object?>[decoded]);
  }

  /// Parses newline-delimited JSON (JSONL) records and infers a unified schema.
  SchemaNode inferJsonl(String source) {
    final samples = parseJsonl(source);
    return inferSamples(samples);
  }

  /// Infers a schema from raw text, choosing JSONL or single JSON mode.
  SchemaNode inferText(String source, {required bool isJsonl}) {
    if (isJsonl) {
      return inferJsonl(source);
    }
    return inferJson(source);
  }

  /// Parses JSONL text into decoded values, skipping blank lines.
  static List<Object?> parseJsonl(String source) {
    final lines = const LineSplitter().convert(source);
    final results = <Object?>[];
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) {
        continue;
      }
      try {
        results.add(jsonDecode(trimmed));
      } on FormatException catch (e) {
        throw FormatException('Invalid JSON on line ${i + 1}: ${e.message}');
      }
    }
    return results;
  }

  /// Detects all matching [StringFormat] values for a string sample.
  static Set<StringFormat> detectStringFormats(String value) {
    final matched = <StringFormat>{};
    if (_uuidPattern.hasMatch(value)) {
      matched.add(StringFormat.uuid);
    }
    if (_isValidIsoDate(value)) {
      matched.add(StringFormat.isoDate);
    }
    if (_isoDateTimePattern.hasMatch(value) &&
        DateTime.tryParse(value) != null) {
      matched.add(StringFormat.isoDateTime);
    }
    if (_emailPattern.hasMatch(value)) {
      matched.add(StringFormat.email);
    }
    if (_urlPattern.hasMatch(value)) {
      final uri = Uri.tryParse(value);
      if (uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty) {
        matched.add(StringFormat.url);
      }
    }
    return matched;
  }

  static bool _isValidIsoDate(String value) {
    final match = _isoDatePattern.firstMatch(value);
    if (match == null) {
      return false;
    }
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) {
      return false;
    }
    if (month < 1 || month > 12 || day < 1 || day > 31) {
      return false;
    }
    final parsed = DateTime.utc(year, month, day);
    return parsed.year == year && parsed.month == month && parsed.day == day;
  }
}

class _NodeBuilder {
  _NodeBuilder(this.options);

  final InferenceOptions options;
  final Set<SchemaType> _types = <SchemaType>{};
  bool _nullable = false;
  int _seenCount = 0;

  Set<StringFormat>? _formats;
  int _stringCount = 0;
  int? _minLength;
  int? _maxLength;

  num? _minNumber;
  num? _maxNumber;

  final Map<String, Object?> _enumValues = <String, Object?>{};
  bool _enumOverflowed = false;
  int _scalarCount = 0;

  int _objectCount = 0;
  final Map<String, int> _propertyCounts = <String, int>{};
  final Map<String, _NodeBuilder> _properties = <String, _NodeBuilder>{};

  _NodeBuilder? _items;

  void observe(Object? value) {
    _seenCount++;
    if (value == null) {
      _nullable = true;
      return;
    }

    if (value is bool) {
      _types.add(SchemaType.boolean);
      _recordEnum(value);
      return;
    }

    if (value is int) {
      _types.add(SchemaType.integer);
      _recordNumber(value);
      _recordEnum(value);
      return;
    }

    if (value is num) {
      _types.add(SchemaType.number);
      _recordNumber(value);
      _recordEnum(value);
      return;
    }

    if (value is String) {
      _types.add(SchemaType.string);
      _recordString(value);
      _recordEnum(value);
      return;
    }

    if (value is List<Object?>) {
      _types.add(SchemaType.array);
      _enumOverflowed = true;
      final itemsBuilder = _items ??= _NodeBuilder(options);
      for (final element in value) {
        itemsBuilder.observe(element);
      }
      return;
    }

    if (value is Map<Object?, Object?>) {
      _types.add(SchemaType.object);
      _enumOverflowed = true;
      _objectCount++;
      for (final entry in value.entries) {
        final key = entry.key.toString();
        _propertyCounts[key] = (_propertyCounts[key] ?? 0) + 1;
        final propBuilder =
            _properties.putIfAbsent(key, () => _NodeBuilder(options));
        propBuilder.observe(entry.value);
      }
      return;
    }

    _types.add(SchemaType.unknown);
    _enumOverflowed = true;
  }

  void _recordNumber(num value) {
    final currentMin = _minNumber;
    if (currentMin == null || value < currentMin) {
      _minNumber = value;
    }
    final currentMax = _maxNumber;
    if (currentMax == null || value > currentMax) {
      _maxNumber = value;
    }
  }

  void _recordString(String value) {
    _stringCount++;
    final length = value.length;
    final currentMin = _minLength;
    if (currentMin == null || length < currentMin) {
      _minLength = length;
    }
    final currentMax = _maxLength;
    if (currentMax == null || length > currentMax) {
      _maxLength = length;
    }
    if (options.detectFormats) {
      final detected = SchemaInferrer.detectStringFormats(value);
      if (_formats == null) {
        _formats = detected;
      } else {
        _formats = _formats!.intersection(detected);
      }
    }
  }

  void _recordEnum(Object value) {
    _scalarCount++;
    if (_enumOverflowed) {
      return;
    }
    final encoded = jsonEncode(value);
    if (_enumValues.containsKey(encoded)) {
      return;
    }
    if (_enumValues.length >= options.maxEnumValues) {
      _enumOverflowed = true;
      _enumValues.clear();
      return;
    }
    _enumValues[encoded] = value;
  }

  SchemaNode build() {
    final resolvedTypes = _types.isEmpty && _nullable
        ? const <SchemaType>{SchemaType.nullType}
        : _types;

    final builtProps = <String, SchemaNode>{};
    final requiredProps = <String>{};
    for (final entry in _properties.entries) {
      builtProps[entry.key] = entry.value.build();
      if (_objectCount > 0 && _propertyCounts[entry.key] == _objectCount) {
        requiredProps.add(entry.key);
      }
    }

    final shouldEmitEnum = !_enumOverflowed &&
        _types.length == 1 &&
        !_types.contains(SchemaType.boolean) &&
        !_types.contains(SchemaType.object) &&
        !_types.contains(SchemaType.array) &&
        _enumValues.isNotEmpty &&
        _scalarCount >= options.minEnumObservations &&
        _enumValues.length < _scalarCount;

    final enumCandidates = <Object?>[];
    if (shouldEmitEnum) {
      final sortedKeys = _enumValues.keys.toList()..sort();
      for (final key in sortedKeys) {
        enumCandidates.add(_enumValues[key]);
      }
    }

    final formats = _stringCount > 0 && _formats != null
        ? _formats!
        : const <StringFormat>{};

    return SchemaNode(
      types: resolvedTypes,
      nullable: _nullable,
      seenCount: _seenCount,
      formats: formats,
      minNumber: _minNumber,
      maxNumber: _maxNumber,
      minLength: _minLength,
      maxLength: _maxLength,
      enumCandidates: enumCandidates,
      properties: builtProps,
      requiredProperties: requiredProps,
      items: _items?.build(),
    );
  }
}
