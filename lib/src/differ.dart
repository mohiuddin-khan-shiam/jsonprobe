import 'schema_node.dart';

/// Impact classification for a single structural schema change.
enum ChangeSeverity {
  breaking('breaking'),
  nonBreaking('non-breaking'),
  info('info');

  const ChangeSeverity(this.wireName);

  /// Canonical JSON representation name.
  final String wireName;
}

/// Specific kind of difference detected between two schemas.
enum ChangeKind {
  fieldAdded('field_added'),
  fieldRemoved('field_removed'),
  requiredAdded('required_added'),
  requiredRemoved('required_removed'),
  typeAdded('type_added'),
  typeRemoved('type_removed'),
  becameNullable('became_nullable'),
  becameNonNullable('became_non_nullable'),
  formatAdded('format_added'),
  formatRemoved('format_removed'),
  enumValueAdded('enum_value_added'),
  enumValueRemoved('enum_value_removed'),
  rangeExpanded('range_expanded'),
  rangeNarrowed('range_narrowed');

  const ChangeKind(this.wireName);

  /// Canonical JSON representation name.
  final String wireName;
}

/// Single change detected while comparing a base and candidate schema.
class SchemaChange {
  const SchemaChange({
    required this.path,
    required this.kind,
    required this.severity,
    required this.message,
    this.before,
    this.after,
  });

  /// JSONPath-style location where the change occurred.
  final String path;

  /// Category of change.
  final ChangeKind kind;

  /// Backward-compatibility severity.
  final ChangeSeverity severity;

  /// Human-readable description of the change.
  final String message;

  /// Previous value, when applicable.
  final Object? before;

  /// New value, when applicable.
  final Object? after;

  /// Serializes this change to a JSON-compatible map.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'path': path,
      'kind': kind.wireName,
      'severity': severity.wireName,
      'message': message,
      if (before != null) 'before': before,
      if (after != null) 'after': after,
    };
  }
}

/// Complete diff result produced by [SchemaDiffer.diff].
class SchemaDiff {
  SchemaDiff(List<SchemaChange> changes)
      : changes = List<SchemaChange>.unmodifiable(changes);

  /// All detected changes in deterministic path order.
  final List<SchemaChange> changes;

  /// Changes classified as [ChangeSeverity.breaking].
  List<SchemaChange> get breakingChanges => changes
      .where((c) => c.severity == ChangeSeverity.breaking)
      .toList(growable: false);

  /// Changes classified as [ChangeSeverity.nonBreaking].
  List<SchemaChange> get nonBreakingChanges => changes
      .where((c) => c.severity == ChangeSeverity.nonBreaking)
      .toList(growable: false);

  /// Informational changes (range adjustments).
  List<SchemaChange> get infoChanges => changes
      .where((c) => c.severity == ChangeSeverity.info)
      .toList(growable: false);

  /// True when at least one breaking change was found.
  bool get hasBreaking => breakingChanges.isNotEmpty;

  /// Serializes this diff to a JSON-compatible map.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'hasBreaking': hasBreaking,
      'summary': <String, Object?>{
        'total': changes.length,
        'breaking': breakingChanges.length,
        'nonBreaking': nonBreakingChanges.length,
        'info': infoChanges.length,
      },
      'changes': changes.map((c) => c.toJson()).toList(growable: false),
    };
  }
}

/// Compares two [SchemaNode] trees and classifies breaking vs non-breaking
/// structural changes.
class SchemaDiffer {
  const SchemaDiffer();

  /// Computes a deterministic structural diff from [base] to [candidate].
  SchemaDiff diff(
    SchemaNode base,
    SchemaNode candidate, {
    String rootPath = r'$',
  }) {
    final changes = <SchemaChange>[];
    _diffNode(base, candidate, rootPath, changes);
    return SchemaDiff(changes);
  }

  void _diffNode(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    _diffNullability(base, candidate, path, changes);
    _diffTypes(base, candidate, path, changes);
    _diffFormats(base, candidate, path, changes);
    _diffEnums(base, candidate, path, changes);
    _diffNumericRange(base, candidate, path, changes);
    _diffProperties(base, candidate, path, changes);
    _diffItems(base, candidate, path, changes);
  }

  void _diffNullability(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    if (!base.nullable && candidate.nullable) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.becameNullable,
          severity: ChangeSeverity.breaking,
          message: 'Field became nullable.',
          before: false,
          after: true,
        ),
      );
    } else if (base.nullable && !candidate.nullable) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.becameNonNullable,
          severity: ChangeSeverity.nonBreaking,
          message: 'Field became non-nullable.',
          before: true,
          after: false,
        ),
      );
    }
  }

  void _diffTypes(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    final intWidenedToNumber = base.types.length == 1 &&
        base.types.contains(SchemaType.integer) &&
        !candidate.types.contains(SchemaType.integer) &&
        candidate.types.contains(SchemaType.number) &&
        candidate.types.length == 1;

    if (intWidenedToNumber) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.typeAdded,
          severity: ChangeSeverity.nonBreaking,
          message: 'Numeric type widened from integer to number.',
          before: SchemaType.integer.wireName,
          after: SchemaType.number.wireName,
        ),
      );
      return;
    }

    final removed = base.types.difference(candidate.types).toList()
      ..sort((a, b) => a.wireName.compareTo(b.wireName));
    for (final type in removed) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.typeRemoved,
          severity: ChangeSeverity.breaking,
          message: 'Type "${type.wireName}" was removed.',
          before: type.wireName,
        ),
      );
    }

    final added = candidate.types.difference(base.types).toList()
      ..sort((a, b) => a.wireName.compareTo(b.wireName));
    for (final type in added) {
      final isWidening = type == SchemaType.number &&
          base.types.contains(SchemaType.integer);
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.typeAdded,
          severity: isWidening
              ? ChangeSeverity.nonBreaking
              : ChangeSeverity.breaking,
          message: isWidening
              ? 'Numeric type widened to include number.'
              : 'Type "${type.wireName}" was added.',
          after: type.wireName,
        ),
      );
    }
  }

  void _diffFormats(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    final removed = base.formats.difference(candidate.formats).toList()
      ..sort((a, b) => a.wireName.compareTo(b.wireName));
    for (final fmt in removed) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.formatRemoved,
          severity: ChangeSeverity.breaking,
          message: 'String format "${fmt.wireName}" is no longer guaranteed.',
          before: fmt.wireName,
        ),
      );
    }

    final added = candidate.formats.difference(base.formats).toList()
      ..sort((a, b) => a.wireName.compareTo(b.wireName));
    for (final fmt in added) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.formatAdded,
          severity: ChangeSeverity.nonBreaking,
          message: 'String format "${fmt.wireName}" is now guaranteed.',
          after: fmt.wireName,
        ),
      );
    }
  }

  void _diffEnums(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    if (base.enumCandidates.isEmpty && candidate.enumCandidates.isEmpty) {
      return;
    }
    final baseSet = base.enumCandidates.map((v) => v.toString()).toSet();
    final candSet = candidate.enumCandidates.map((v) => v.toString()).toSet();

    final removed = baseSet.difference(candSet).toList()..sort();
    for (final value in removed) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.enumValueRemoved,
          severity: ChangeSeverity.breaking,
          message: 'Enum candidate "$value" was removed.',
          before: value,
        ),
      );
    }

    final added = candSet.difference(baseSet).toList()..sort();
    for (final value in added) {
      changes.add(
        SchemaChange(
          path: path,
          kind: ChangeKind.enumValueAdded,
          severity: ChangeSeverity.nonBreaking,
          message: 'Enum candidate "$value" was added.',
          after: value,
        ),
      );
    }
  }

  void _diffNumericRange(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    final bMin = base.minNumber;
    final cMin = candidate.minNumber;
    if (bMin != null && cMin != null && cMin != bMin) {
      final expanded = cMin < bMin;
      changes.add(
        SchemaChange(
          path: path,
          kind: expanded ? ChangeKind.rangeExpanded : ChangeKind.rangeNarrowed,
          severity: ChangeSeverity.info,
          message: expanded
              ? 'Minimum numeric value decreased from $bMin to $cMin.'
              : 'Minimum numeric value increased from $bMin to $cMin.',
          before: bMin,
          after: cMin,
        ),
      );
    }

    final bMax = base.maxNumber;
    final cMax = candidate.maxNumber;
    if (bMax != null && cMax != null && cMax != bMax) {
      final expanded = cMax > bMax;
      changes.add(
        SchemaChange(
          path: path,
          kind: expanded ? ChangeKind.rangeExpanded : ChangeKind.rangeNarrowed,
          severity: ChangeSeverity.info,
          message: expanded
              ? 'Maximum numeric value increased from $bMax to $cMax.'
              : 'Maximum numeric value decreased from $bMax to $cMax.',
          before: bMax,
          after: cMax,
        ),
      );
    }
  }

  void _diffProperties(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    final allKeys = <String>{
      ...base.properties.keys,
      ...candidate.properties.keys,
    }.toList()
      ..sort();

    for (final key in allKeys) {
      final childPath = '$path.$key';
      final baseProp = base.properties[key];
      final candProp = candidate.properties[key];
      final baseReq = base.requiredProperties.contains(key);
      final candReq = candidate.requiredProperties.contains(key);

      if (baseProp != null && candProp == null) {
        changes.add(
          SchemaChange(
            path: childPath,
            kind: ChangeKind.fieldRemoved,
            severity: ChangeSeverity.breaking,
            message: 'Property "$key" was removed.',
            before: key,
          ),
        );
        continue;
      }

      if (baseProp == null && candProp != null) {
        changes.add(
          SchemaChange(
            path: childPath,
            kind: ChangeKind.fieldAdded,
            severity: candReq
                ? ChangeSeverity.breaking
                : ChangeSeverity.nonBreaking,
            message: candReq
                ? 'Required property "$key" was added.'
                : 'Optional property "$key" was added.',
            after: key,
          ),
        );
        continue;
      }

      if (baseProp != null && candProp != null) {
        if (!baseReq && candReq) {
          changes.add(
            SchemaChange(
              path: childPath,
              kind: ChangeKind.requiredAdded,
              severity: ChangeSeverity.breaking,
              message: 'Property "$key" changed from optional to required.',
              before: false,
              after: true,
            ),
          );
        } else if (baseReq && !candReq) {
          changes.add(
            SchemaChange(
              path: childPath,
              kind: ChangeKind.requiredRemoved,
              severity: ChangeSeverity.nonBreaking,
              message: 'Property "$key" changed from required to optional.',
              before: true,
              after: false,
            ),
          );
        }
        _diffNode(baseProp, candProp, childPath, changes);
      }
    }
  }

  void _diffItems(
    SchemaNode base,
    SchemaNode candidate,
    String path,
    List<SchemaChange> changes,
  ) {
    final baseItems = base.items;
    final candItems = candidate.items;
    if (baseItems != null && candItems != null) {
      _diffNode(baseItems, candItems, '$path[*]', changes);
    }
  }
}
