import 'dart:io';
import 'package:flutter/services.dart';

const _alerts = MethodChannel('me.linwan.synology/alerts');

Future<bool> requestAlerts() async {
  if (!Platform.isAndroid) return false;
  try {
    return await _alerts.invokeMethod<bool>('request') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<void> showAlert(String message) async {
  if (!Platform.isAndroid) return;
  try {
    await _alerts.invokeMethod<void>('show', message);
  } on PlatformException {
    // The user can revoke OS notifications at any time.
  } on MissingPluginException {
    // Keep the in-app notification when the OS channel is unavailable.
  }
}
