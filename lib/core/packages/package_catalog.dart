import 'dart:convert';
import 'dart:typed_data';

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
Uint8List? packageIcon(Object? value) {
  if (value is! String || value.length > 350000) return null;
  final match =
      RegExp(r'^data:image/(?:png|jpeg|webp);base64,').firstMatch(value);
  if (match == null) return null;
  try {
    return base64Decode(value.substring(match.end));
  } on FormatException {
    return null;
  }
}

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
  return value.replaceAll(RegExp(r'<[^>]*>'), '').trim();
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
      this.releaseNotes = '',
      this.source = CatalogSource.unknown,
      this.releasedAt,
      this.icon,
      this.dependencies = const []});
  final String id,
      name,
      version,
      publisher,
      description,
      sourceId,
      category,
      releaseNotes;
  final CatalogSource source;
  final DateTime? releasedAt;
  final Uint8List? icon;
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
    // Source IDs distinguish channels. They do not prove ownership.
    return CatalogEntry(
        id: id,
        name: text('name').isEmpty ? id : text('name'),
        version: text('version'),
        publisher: text('maintainer').isEmpty
            ? text('distributor')
            : text('maintainer'),
        sourceId: packageIdentifier.hasMatch(sourceId) ? sourceId : '',
        category: categories[text('category_id')] ??
            categories[text('category')] ??
            text('category'),
        releasedAt: _date(text('release_date')),
        releaseNotes: text('release_notes'),
        description: text('description'),
        icon: packageIcon(field('icon')),
        dependencies: List.unmodifiable([
          if (deps is List)
            for (final dep in deps)
              if ((dep is Map ? dep['id'] : dep) case final String name
                  when packageIdentifier.hasMatch(name))
                name
        ]));
  }
}

class CatalogSnapshot {
  const CatalogSnapshot({required this.entries, this.complete = false});
  final List<CatalogEntry> entries;
  final bool complete;

  factory CatalogSnapshot.parse(Object? data) {
    if (data is! Map || data['packages'] is! List) {
      throw const FormatException();
    }
    final categories = <String, String>{};
    final groups = data['categories'];
    if (groups is List) {
      for (final group in groups.whereType<Map>()) {
        final id = packageText(group['id']), name = packageText(group['name']);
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
        entries: List.unmodifiable(entries),
        complete: data['complete'] == true && invalid == 0);
  }

  List<CatalogEntry> get latest =>
      entries.where((e) => e.releasedAt != null).toList()
        ..sort((a, b) => b.releasedAt!.compareTo(a.releasedAt!));

  CatalogEntry? find(String id) =>
      entries.where((e) => e.id == id).singleOrNull;

  Map<String, String> get versions {
    final result = <String, String>{};
    final seen = <String>{};
    for (final entry in entries) {
      if (!seen.add(entry.id)) {
        result.remove(entry.id);
      } else if (entry.version.isNotEmpty) {
        result[entry.id] = entry.version;
      }
    }
    return result;
  }
}
