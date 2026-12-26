import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'app_version.dart';
import 'screens/auth_screen.dart';
import 'screens/doubts_screen.dart';
import 'screens/groups_screen.dart';
import 'screens/home_shell.dart';
import 'screens/notifications_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/alarms.dart';
import 'services/app_update.dart';
import 'services/home_widget_sync.dart';
import 'services/push.dart';
import 'supabase_config.dart';
import 'theme.dart';
import 'widgets/common.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AlarmService.instance.init();
  unawaited(PushService.init());
  try {
    await HomeWidget.registerInteractivityCallback(HomeWidgetSync.backgroundCallback);
  } catch (_) {
    // Home-screen widgets are Android-only.
  }

  if (!SupabaseConfig.isConfigured) {
    runApp(const _SetupApp());
    return;
  }

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.publishableKey,
  );

  final state = AppState(Supabase.instance.client);
  runApp(HiveApp(state: state));
  unawaited(state.boot());
  unawaited(PushService.listen(onOpen: _openDeepLink));
}

/// Opens the screen a push notification points at.
Future<void> _openDeepLink(String link) async {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  if (link.startsWith('doubt')) {
    await nav.push(MaterialPageRoute(builder: (_) => const DoubtsScreen()));
  } else if (link.startsWith('chat')) {
    await nav.push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  } else {
    await nav.push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }
}

class HiveApp extends StatelessWidget {
  const HiveApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return HiveScope(
      state: state,
      child: MaterialApp(
        title: 'Padhora',
        navigatorKey: appNavigatorKey,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const UpdateGate(child: _RootGate()),
      ),
    );
  }
}

/// Blocks old app builds as soon as the website publishes a newer
/// `version.json` with a higher `minVersionCode`. When offline, the app opens.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  AppUpdateInfo? _info;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final info = await fetchUpdateInfo();
    if (!mounted) return;
    setState(() {
      _info = info;
      _checking = false;
    });
  }

  Future<void> _openDownload() async {
    final url = _info?.downloadUrl ?? kDownloadPageUrl;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info != null && info.updateRequired) {
      return _ForceUpdateScreen(
        info: info,
        onUpdate: _openDownload,
        onRetry: _check,
      );
    }
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      );
    }
    return widget.child;
  }
}

class _ForceUpdateScreen extends StatelessWidget {
  const _ForceUpdateScreen({
    required this.info,
    required this.onUpdate,
    required this.onRetry,
  });

  final AppUpdateInfo info;
  final VoidCallback onUpdate;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: Hive.backdrop),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Hive.primary.withValues(alpha: 0.4),
                          blurRadius: 36,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Image.asset('assets/branding/logo.png', fit: BoxFit.cover),
                  ),
                  const SizedBox(height: 26),
                  const Text(
                    'Update Padhora to continue',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    info.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Hive.muted, fontSize: 13.5, height: 1.55),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: Hive.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Hive.line),
                    ),
                    child: Text(
                      'Installed: v$kAppVersionName ($kAppVersionCode)  ·  Latest: v${info.latestVersionName} (${info.latestVersionCode})',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton.icon(
                    onPressed: onUpdate,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Download update'),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('I updated · check again'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Old versions stop working after a new release. Your data stays safe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  bool? _seenIntro;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() => _seenIntro = prefs.getBool('seen_intro') ?? false);
    });
  }

  Future<void> _markIntroSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('seen_intro', true);
    if (mounted) setState(() => _seenIntro = true);
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);

    if (_seenIntro == null) return const _Splash();

    if (!state.signedIn) {
      if (!_seenIntro!) {
        return OnboardingScreen(onFinish: _markIntroSeen);
      }
      return const AuthScreen();
    }

    if (state.loading && !state.ready) return const _Splash();

    if (state.error != null && !state.ready) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 44, color: Hive.muted),
                  const SizedBox(height: 18),
                  const Text(
                    'Could not load your hive',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Hive.muted, height: 1.5),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: () => state.refresh(),
                    child: const Text('Try again'),
                  ),
                  TextButton(
                    onPressed: () => state.signOut(),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Sections are joined after signup, never during registration. A student
    // without a group starts on "find your group", but can skip it and use
    // their own timetable and alarms until they join one.
    if (state.me?.sectionId == null && !state.soloMode) {
      return const GroupsScreen(gate: true);
    }

    return const HomeShell();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1B1540), Hive.bg],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96,
                height: 96,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Hive.primary.withValues(alpha: 0.55),
                      blurRadius: 46,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: Image.asset('assets/branding/logo.png', fit: BoxFit.cover),
              ),
              const SizedBox(height: 22),
              const Text(
                'Padhora',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Plan · Show up · Earn',
                style: TextStyle(color: Hive.muted, fontSize: 13, letterSpacing: 1.2),
              ),
              const SizedBox(height: 30),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown when the app was built without Supabase credentials.
class _SetupApp extends StatelessWidget {
  const _SetupApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 40),
                const Icon(Icons.settings_suggest_rounded, size: 40, color: Hive.primary),
                const SizedBox(height: 20),
                const Text(
                  'Connect Supabase first',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Open lib/supabase_config.dart and paste your project URL and publishable key '
                  '(Supabase → Project Settings → API Keys → Publishable and secret keys). '
                  'Then run the SQL in supabase/schema.sql.',
                  style: TextStyle(color: Hive.muted, height: 1.6),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Or build with:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Hive.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Hive.line),
                  ),
                  child: const Text(
                    'flutter build apk --release \\\n'
                    '  --dart-define=SUPABASE_URL=https://xxx.supabase.co \\\n'
                    '  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...',
                    style: TextStyle(fontSize: 11.5, height: 1.6, fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
