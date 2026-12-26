import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../app_version.dart';

/// Release details published on the Padhora website (`version.json`).
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.minVersionCode,
    required this.latestVersionCode,
    required this.latestVersionName,
    required this.downloadUrl,
    required this.message,
  });

  final int minVersionCode;
  final int latestVersionCode;
  final String latestVersionName;
  final String downloadUrl;
  final String message;

  bool get updateRequired => minVersionCode > kAppVersionCode;
  bool get updateAvailable => latestVersionCode > kAppVersionCode;
}

/// Reads the latest release manifest from the website.
///
/// If the phone is offline or the file is missing, it returns null so the app
/// still opens. A published manifest with a higher `minVersionCode` blocks the
/// old build and asks the student to update.
Future<AppUpdateInfo?> fetchUpdateInfo() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final request = await client
        .getUrl(Uri.parse(kUpdateManifestUrl))
        .timeout(const Duration(seconds: 5));
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join();
    final raw = jsonDecode(body);
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    int intOf(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? 0;
    }

    return AppUpdateInfo(
      minVersionCode: intOf(map['minVersionCode']),
      latestVersionCode: intOf(map['latestVersionCode'] ?? map['minVersionCode']),
      latestVersionName: '${map['latestVersionName'] ?? kAppVersionName}',
      downloadUrl: '${map['downloadUrl'] ?? kDownloadPageUrl}',
      message: '${map['message'] ?? 'Update Padhora to keep using the app.'}',
    );
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
