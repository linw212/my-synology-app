import 'lan_discovery.dart';

bool get lanDiscoverySupported => false;

Stream<List<LanNasDevice>> scanLanDevices({
  Duration timeout = const Duration(seconds: 4),
}) =>
    Stream.value(const <LanNasDevice>[]);
