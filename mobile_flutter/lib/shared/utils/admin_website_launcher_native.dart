import 'package:flutter/services.dart';

const _channel = MethodChannel(
  'com.virtualexhibition.mobile_flutter/admin_website',
);

Future<bool> openAdminWebsite(Future<String> Function() urlBuilder) async {
  try {
    final url = await urlBuilder();
    return await _channel.invokeMethod<bool>('open', {'url': url}) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
