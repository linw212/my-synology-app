import 'dart:typed_data';

import 'package_icon.dart';
export 'package_icon.dart' show packageIcon;

enum UpdateEvidence { confirmed, newer, current, unknown }

enum CatalogSource { official, community, unknown }

UpdateEvidence assessUpdate({required bool dsmUpgrade, required bool? newer}) =>
    dsmUpgrade
        ? UpdateEvidence.confirmed
        : switch (newer) {
            true => UpdateEvidence.newer,
            false => UpdateEvidence.current,
            null => UpdateEvidence.unknown,
          };

final packageIdentifier = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]{0,127}$');
bool enabledFlag(Object? flag) => flag == true || flag == 'true' || flag == 1;

bool? comparePackageVersion(String candidate, String installed) {
  // Compare the release first. The dash suffix is a DSM build number.
  final numeric =
      RegExp(r'^([0-9]{1,10}(?:\.[0-9]{1,10}){0,7})(?:-([0-9]{1,10}))?$');
  final next = numeric.firstMatch(candidate);
  final current = numeric.firstMatch(installed);
  if (next == null || current == null) return null;
  List<int> parts(RegExpMatch match) =>
      match[1]!.split('.').map(int.parse).toList();
  final a = parts(next), b = parts(current);
  for (int i = 0; i < a.length || i < b.length; i++) {
    final difference = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (difference != 0) return difference > 0;
  }
  if (next[2] != null && current[2] != null) {
    return int.parse(next[2]!) > int.parse(current[2]!);
  }
  return next[2] == current[2] ? false : null;
}

String packageText(Object? value) {
  if (value is! String ||
      RegExp(r'://|_sid\s*=|synotoken\s*=', caseSensitive: false)
          .hasMatch(value)) {
    return '';
  }
  return value
      .replaceAll(
          RegExp(r'<(?:br\s*/?|/p|/li|/h[1-6])>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

class CatalogEntry {
  const CatalogEntry(
      {required this.id,
      required this.name,
      this.version = '',
      this.publisher = '',
      this.description = '',
      this.sourceId = '',
      this.category = '',
      this.categories = const [],
      this.releaseNotes = '',
      this.source = CatalogSource.unknown,
      this.releasedAt,
      this.icon,
      this.iconPath,
      this.thumbLink,
      this.dependencies = const []});
  final String id,
      name,
      version,
      publisher,
      description,
      sourceId,
      category,
      releaseNotes;
  final List<String> categories;
  final CatalogSource source;
  final DateTime? releasedAt;
  final Uint8List? icon;
  final String? iconPath;
  final String? thumbLink;
  final List<String> dependencies;

  bool matches(String query) => [id, name, publisher]
      .any((field) => field.toLowerCase().contains(query.trim().toLowerCase()));

  // Only explicit calendar dates. DSM timestamps have no verified unit or meaning.
  static DateTime? _date(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
    final date = DateTime.tryParse(value);
    return date != null && date.toIso8601String().startsWith(value)
        ? date
        : null;
  }

  static CatalogEntry? parse(Object? raw, Map<String, String> categories) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || !packageIdentifier.hasMatch(id)) return null;
    final additional = raw['additional'];
    Object? field(String key) =>
        (additional is Map ? additional[key] : null) ?? raw[key];
    String text(String key) => packageText(field(key));
    final deps = field('deppkgs');
    final sourceId = text('source_id');
    final image = parsePackageIcon(field);
    final rawName = text('dname');
    final name = rawName.isNotEmpty
        ? rawName
        : text('name').isNotEmpty
            ? text('name')
            : id;
    final rawDesc = text('desc');
    final description = rawDesc.isNotEmpty ? rawDesc : text('description');
    final rawNotes = text('release_notes');
    final releaseNotes = rawNotes.isNotEmpty ? rawNotes : text('changelog');
    final source = switch (text('source').toLowerCase()) {
      'syno' => CatalogSource.official,
      'others' => CatalogSource.community,
      _ => CatalogSource.unknown,
    };
    final resolvedCategories = <String>[];
    void addCategory(String key) {
      final cleaned = packageText(key);
      if (cleaned.isEmpty) return;
      final label = categories[cleaned] ?? cleaned;
      if (label.isNotEmpty && !resolvedCategories.contains(label)) {
        resolvedCategories.add(label);
      }
    }

    final rawCategory = field('category');
    if (rawCategory is List) {
      for (final item in rawCategory) {
        if (item is String) addCategory(item);
      }
    } else {
      final byId = text('category_id');
      if (byId.isNotEmpty) {
        addCategory(byId);
      } else {
        addCategory(text('category'));
      }
    }
    final Iterable<Object?> depEntries = deps is Map
        ? deps.keys
        : deps is List
            ? deps
            : deps is String
                ? deps.split(RegExp(r'[:;,\s]+'))
                : const [];
    final depNames = <String>{};
    for (final dep in depEntries) {
      final rawDep = dep is Map ? dep['id'] ?? dep['name'] : dep;
      if (rawDep is! String) continue;
      final depId = rawDep.trim().replaceFirst(RegExp(r'[<>=!].*$'), '').trim();
      if (packageIdentifier.hasMatch(depId)) depNames.add(depId);
    }
    // Source IDs distinguish channels.
    return CatalogEntry(
        id: id,
        name: name,
        version: text('version'),
        publisher: text('maintainer').isEmpty
            ? text('distributor')
            : text('maintainer'),
        sourceId: packageIdentifier.hasMatch(sourceId) ? sourceId : '',
        category: resolvedCategories.isNotEmpty ? resolvedCategories.first : '',
        categories: List.unmodifiable(resolvedCategories),
        source: source,
        releasedAt: _date(text('release_date')),
        releaseNotes: releaseNotes,
        description: description,
        icon: image.bytes,
        iconPath: image.path,
        thumbLink: parsePackageThumbLink(field),
        dependencies: List.unmodifiable(depNames));
  }
}

class CatalogSnapshot {
  CatalogSnapshot({required List<CatalogEntry> entries, this.complete = false})
      : entries = List.unmodifiable(entries) {
    for (final entry in this.entries) {
      final id = entry.id;
      // A third occurrence must not make an ambiguous ID unique again.
      _byId[id] = _byId.containsKey(id) ? null : entry;
    }
  }
  final List<CatalogEntry> entries;
  final bool complete;
  final _byId = <String, CatalogEntry?>{};

  factory CatalogSnapshot.parse(Object? data) {
    if (data is! Map || data['packages'] is! List) {
      throw const FormatException();
    }
    final categories = <String, String>{};
    final groups = data['categories'];
    if (groups is List) {
      for (final group in groups.whereType<Map>()) {
        final id = packageText(group['id']);
        final dname = packageText(group['dname']);
        final name = dname.isNotEmpty ? dname : packageText(group['name']);
        if (id.isNotEmpty && name.isNotEmpty) categories[id] = name;
      }
    }
    final rows = data['packages'] as List;
    final entries = <CatalogEntry>[];
    // Keep conflicting versions ambiguous for both find() and versions.
    final seen = <(String, String, String)>{};
    var invalid = 0;
    for (final row in rows) {
      final entry = CatalogEntry.parse(row, categories);
      if (entry == null) {
        invalid++;
        continue;
      }
      final extra = row['additional'];
      if (enabledFlag(row['beta']) ||
          enabledFlag(row['is_beta']) ||
          extra is Map &&
              (enabledFlag(extra['beta']) || enabledFlag(extra['is_beta'])) ||
          entry.version.toLowerCase().contains('beta')) {
        continue;
      }
      if (entry.sourceId.isNotEmpty &&
          !seen.add((entry.id, entry.sourceId, entry.version))) {
        continue;
      }
      entries.add(entry);
    }
    if (rows.isNotEmpty && invalid == rows.length) {
      throw const FormatException();
    }
    return CatalogSnapshot(
        entries: entries, complete: data['complete'] == true && invalid == 0);
  }

  late final List<CatalogEntry> latest = List.unmodifiable(
      entries.where((e) => e.releasedAt != null).toList()
        ..sort((a, b) => b.releasedAt!.compareTo(a.releasedAt!)));

  CatalogEntry? find(String id) => _byId[id];

  Map<String, String> get versions => {
        for (final row in _byId.entries)
          if (row.value case final entry? when entry.version.isNotEmpty)
            row.key: entry.version,
      };
}
