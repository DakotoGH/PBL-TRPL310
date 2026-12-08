import 'admin_website_launcher_stub.dart'
    if (dart.library.html) 'admin_website_launcher_web.dart'
    if (dart.library.io) 'admin_website_launcher_native.dart'
    as platform;

Future<bool> openAdminWebsite(Future<String> Function() urlBuilder) =>
    platform.openAdminWebsite(urlBuilder);
