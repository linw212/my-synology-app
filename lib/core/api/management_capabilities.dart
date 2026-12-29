/// Select only method versions tested by this client. A returned entry does not
/// grant access. Management traffic must stay on the configured DSM origin.
({int version, bool json})? managementCapability(
    Object? spec, Set<int> versions) {
  if (spec is! Map || spec['path'] != 'entry.cgi') return null;
  final min = int.tryParse('${spec['minVersion'] ?? 1}');
  final max = int.tryParse('${spec['maxVersion']}');
  if (min == null || max == null || min < 1 || max < min) return null;
  int? version;
  for (final v in versions) {
    if (v >= min && v <= max && (version == null || v > version)) {
      version = v;
    }
  }
  if (version == null) return null;
  return (version: version, json: spec['requestFormat'] == 'JSON');
}
