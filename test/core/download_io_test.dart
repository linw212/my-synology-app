@TestOn('vm')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/utils/platform_download_io.dart';

void main() {
  test('并发下载不会覆盖同名文件或越过下载目录', () async {
    final dir = await Directory.systemTemp.createTemp('syno-download-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = await reserveDownload(dir, 'photo.jpg');
    await file.writeAsString('keep');
    final results = await Future.wait(
        [for (var i = 0; i < 3; i++) reserveDownload(dir, 'photo.jpg')]);
    expect(results.map((f) => f.path).toSet(), hasLength(3));
    expect(await file.readAsString(), 'keep');
    final outside = await reserveDownload(dir, '../a/b.txt');
    expect(outside.parent.path, dir.path);
  });
}
