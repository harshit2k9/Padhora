/// Keep these two values in sync with `version:` in pubspec.yaml.
/// [kAppVersionCode] must match the build number after the `+`.
const int kAppVersionCode = 10;
const String kAppVersionName = '1.2.0';

/// Where the app reads the latest release info from the Padhora website.
/// Update this file on the website when you release a new build.
const String kUpdateManifestUrl = 'https://padhora.freebuff.site/version.json';

/// Fallback download page when the manifest does not give one.
const String kDownloadPageUrl = 'https://padhora.freebuff.site/';
