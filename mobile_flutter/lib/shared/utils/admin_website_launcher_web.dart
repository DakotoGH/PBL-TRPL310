// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

Future<bool> openAdminWebsite(Future<String> Function() urlBuilder) async {
  final dynamic target = html.window.open('about:blank', '_blank');
  if (target == null) return false;

  try {
    final url = await urlBuilder();
    target.location.href = url;
    return true;
  } catch (_) {
    target.close();
    rethrow;
  }
}
