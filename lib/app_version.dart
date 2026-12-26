/// Keep these two values in sync with `version:` in pubspec.yaml.
/// [kAppVersionCode] must match the build number after the `+`.
const int kAppVersionCode = 12;
const String kAppVersionName = '1.2.2';

/// Where the app reads the latest release info from the Padhora website.
/// Update this file on the website when you release a new build.
const String kUpdateManifestUrl = 'https://padhora.pages.dev/version.json';

/// Fallback download page when the manifest does not give one.
const String kDownloadPageUrl = 'https://padhora.pages.dev/';
