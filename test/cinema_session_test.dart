import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/cinema/playback_session.dart';

void main() {
  test('释放播放器失败仍按顺序关回环与远端，重复释放幂等', () async {
    final events = <String>[];
    final session = PlaybackSession();
    session.releasePlayer = () async {
      events.add('player');
      throw StateError('disposed');
    };
    session.releaseLocal = () async {
      events.add('local');
      throw StateError('closed');
    };
    session.releaseRemote = () async {
      events.add('remote');
    };
    await Future.wait([session.close(), session.close()]);
    expect(events, ['player', 'local', 'remote']);
  });
}
