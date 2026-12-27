/// Supported structural JSON value types inferred by jsonprobe.
enum SchemaType {
  nullType('null'),
  boolean('boolean'),
  integer('integer'),
  number('number'),
  string('string'),
  array('array'),
  object('object'),
  unknown('unknown');

  const SchemaType(this.wireName);

  /// Canonical JSON representation name.
  final String wireName;

  /// Parses a canonical wire name back into a [SchemaType].
  static SchemaType fromWireName(String name) {
    for (final value in SchemaType.values) {
      if (value.wireName == name) {
        return value;
      }
    }
    throw FormatException('Unknown schema type: $name');
  }
}

/// String formats detected heuristically during schema inference.
enum StringFormat {
  isoDate('iso-date'),
  isoDateTime('iso-datetime'),
  url('url'),
  email('email'),
  uuid('uuid');

  const StringFormat(this.wireName);

  /// Canonical JSON representation name.
  final String wireName;

  /// Parses a canonical wire name back into a [StringFormat].
  static StringFormat fromWireName(String name) {
    for (final value in StringFormat.values) {
      if (value.wireName == name) {
        return value;
      }
    }
    throw FormatException('Unknown string format: $name');
  }
}

/// Immutable inferred schema node describing one JSON value position.
class SchemaNode {
  SchemaNode({
    required Set<SchemaType> types,
    this.nullable = false,
    this.seenCount = 0,
    Set<StringFormat>? formats,
    this.minNumber,
    this.maxNumber,
    this.minLength,
    this.maxLength,
    List<Object?>? enumCandidates,
    Map<String, SchemaNode>? properties,
    Set<String>? requiredProperties,
    this.items,
  })  : types = Set<SchemaType>.unmodifiable(types),
        formats = Set<StringFormat>.unmodifiable(
          formats ?? const <StringFormat>{},
        ),
        enumCandidates = List<Object?>.unmodifiable(
          enumCandidates ?? const <Object?>[],
        ),
        properties = Map<String, SchemaNode>.unmodifiable(
          properties ?? const <String, SchemaNode>{},
        ),
        requiredProperties = Set<String>.unmodifiable(
          requiredProperties ?? const <String>{},
        );

  /// Observed value types (excluding `null`, tracked via [nullable]).
  final Set<SchemaType> types;

  /// Whether `null` was observed at least once.
  final bool nullable;

  /// Total number of samples observed at this node.
  final int seenCount;

  /// String formats matching every non-null string observed at this node.
  final Set<StringFormat> formats;

  /// Minimum observed numeric value when numeric samples are present.
  final num? minNumber;

  /// Maximum observed numeric value when numeric samples are present.
  final num? maxNumber;

  /// Minimum observed string length when string samples are present.
  final int? minLength;

  /// Maximum observed string length when string samples are present.
  final int? maxLength;

  /// Bounded list of distinct non-null scalar values (enum candidates).
  final List<Object?> enumCandidates;

  /// Inferred schemas for object properties.
  final Map<String, SchemaNode> properties;

  /// Property names observed in every object sample at this node.
  final Set<String> requiredProperties;

  /// Inferred element schema when [types] contains [SchemaType.array].
  final SchemaNode? items;

  /// Returns true when this node represents only an object shape.
  bool get isObject =>
      types.contains(SchemaType.object) && properties.isNotEmpty;

  /// Returns true when this node represents an array shape.
  bool get isArray => types.contains(SchemaType.array) && items != null;

  /// Serializes this node to a deterministic JSON-compatible map.
  Map<String, Object?> toJson() {
    final sortedTypes = types.map((t) => t.wireName).toList()..sort();
    final map = <String, Object?>{
      'types': sortedTypes,
      'nullable': nullable,
      'seenCount': seenCount,
    };

    if (formats.isNotEmpty) {
      final sortedFormats = formats.map((f) => f.wireName).toList()..sort();
      map['formats'] = sortedFormats;
    }
    if (minNumber != null) {
      map['min'] = minNumber;
    }
    if (maxNumber != null) {
      map['max'] = maxNumber;
    }
    if (minLength != null) {
      map['minLength'] = minLength;
    }
    if (maxLength != null) {
      map['maxLength'] = maxLength;
    }
    if (enumCandidates.isNotEmpty) {
      map['enumCandidates'] = enumCandidates;
    }
    if (properties.isNotEmpty) {
      final sortedKeys = properties.keys.toList()..sort();
      final props = <String, Object?>{};
      for (final key in sortedKeys) {
        props[key] = properties[key]!.toJson();
      }
      map['properties'] = props;
      final sortedRequired = requiredProperties.toList()..sort();
      map['required'] = sortedRequired;
    }
    if (items != null) {
      map['items'] = items!.toJson();
    }
    return map;
  }

  /// Deserializes a [SchemaNode] produced by [toJson].
  static SchemaNode fromJson(Map<String, Object?> json) {
    final rawTypes = json['types'];
    final types = <SchemaType>{};
    if (rawTypes is List<Object?>) {
      for (final item in rawTypes) {
        if (item is String) {
          types.add(SchemaType.fromWireName(item));
        } else {
          throw const FormatException('Schema "types" entries must be strings');
        }
      }
    }

    final rawFormats = json['formats'];
    final formats = <StringFormat>{};
    if (rawFormats is List<Object?>) {
      for (final item in rawFormats) {
        if (item is String) {
          formats.add(StringFormat.fromWireName(item));
        }
      }
    }

    final properties = <String, SchemaNode>{};
    final rawProps = json['properties'];
    if (rawProps is Map<String, Object?>) {
      for (final entry in rawProps.entries) {
        final value = entry.value;
        if (value is Map<String, Object?>) {
          properties[entry.key] = SchemaNode.fromJson(value);
        } else {
          throw FormatException(
            'Property "${entry.key}" schema must be a JSON object',
          );
        }
      }
    }

    final requiredProps = <String>{};
    final rawRequired = json['required'];
    if (rawRequired is List<Object?>) {
      for (final item in rawRequired) {
        if (item is String) {
          requiredProps.add(item);
        }
      }
    }

    final rawItems = json['items'];
    SchemaNode? itemsNode;
    if (rawItems is Map<String, Object?>) {
      itemsNode = SchemaNode.fromJson(rawItems);
    }

    final rawEnum = json['enumCandidates'];
    final enumList = <Object?>[];
    if (rawEnum is List<Object?>) {
      enumList.addAll(rawEnum);
    }

    final rawNullable = json['nullable'];
    final rawSeen = json['seenCount'];
    final rawMin = json['min'];
    final rawMax = json['max'];
    final rawMinLen = json['minLength'];
    final rawMaxLen = json['maxLength'];

    return SchemaNode(
      types: types,
      nullable: rawNullable is bool ? rawNullable : false,
      seenCount: rawSeen is int ? rawSeen : 0,
      formats: formats,
      minNumber: rawMin is num ? rawMin : null,
      maxNumber: rawMax is num ? rawMax : null,
      minLength: rawMinLen is int ? rawMinLen : null,
      maxLength: rawMaxLen is int ? rawMaxLen : null,
      enumCandidates: enumList,
      properties: properties,
      requiredProperties: requiredProps,
      items: itemsNode,
    );
  }
}
