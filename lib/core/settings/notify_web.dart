import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<bool> requestAlerts() async {
  try {
    return (await web.Notification.requestPermission().toDart).toDart ==
        'granted';
  } catch (_) {
    return false;
  }
}

void showAlert(String message) {
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification(
          'My Synology NAS', web.NotificationOptions(body: message));
    }
  } catch (_) {
    // 浏览器可能仅允许通过 service worker 发通知，仍保留应用内提示。
  }
}
