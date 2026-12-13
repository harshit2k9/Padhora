import 'package:flutter/material.dart';

import '../models.dart';
import '../services/focus_native.dart';
import '../theme.dart';
import '../widgets/app_picker.dart';
import '../widgets/common.dart';

/// Today's device screen time, split into time in the focus allow-list
/// ("study apps") and the rest. Android only: it reads usage stats.
class ScreenTimeScreen extends StatefulWidget {
  const ScreenTimeScreen({super.key});

  @override
  State<ScreenTimeScreen> createState() => _ScreenTimeScreenState();
}

class _ScreenTimeScreenState extends State<ScreenTimeScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _granted = false;
  List<AppUsage> _usage = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the Settings page that grants usage access.
    if (state == AppLifecycleState.resumed && !_loading) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    if (!FocusNative.isAndroid) {
      setState(() {
        _loading = false;
        _granted = false;
      });
      return;
    }
    final granted = await FocusNative.usageAccessGranted();
    final usage = granted ? await FocusNative.usageToday() : <AppUsage>[];
    if (!mounted) return;
    setState(() {
      _granted = granted;
      _usage = usage;
      _loading = false;
    });
  }

  Future<void> _requestAccess() async {
    await FocusNative.requestUsageAccess();
    if (!mounted) return;
    showToast(context, 'Allow usage access for Padhora, then come back.');
  }

  Future<void> _chooseApps() async {
    final state = HiveScope.of(context);
    final picked = await showAppPicker(context, state.allowedApps);
    if (picked == null) return;
    await state.setAllowedApps(picked);
  }

  Future<void> _toggleApp(String package) async {
    final state = HiveScope.of(context);
    final next = {...state.allowedApps};
    if (!next.remove(package)) next.add(package);
    await state.setAllowedApps(next);
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final allowed = state.allowedApps;
    final total = _usage.fold<int>(0, (sum, a) => sum + a.minutes);
    final study = _usage
        .where((a) => allowed.contains(a.package))
        .fold<int>(0, (sum, a) => sum + a.minutes);
    final other = total - study;

    return Scaffold(
      backgroundColor: Hive.bg,
      appBar: AppBar(
        title: const Text('Screen time'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _load,
          color: Hive.primary,
          backgroundColor: Hive.surface,
          child: _buildBody(total, study, other, allowed.length),
        ),
      ),
    );
  }

  Widget _buildBody(int total, int study, int other, int allowedCount) {
    if (_loading) return const Center(child: Loader());

    if (!FocusNative.isAndroid) {
      return ListView(
        padding: kPage.copyWith(bottom: 32),
        children: const [
          EmptyState(
            icon: Icons.hourglass_bottom_rounded,
            title: 'Screen time is Android only',
            message: 'Padhora reads the Android usage stats. This device does not share them.',
          ),
        ],
      );
    }

    if (!_granted) {
      return ListView(
        padding: kPage.copyWith(bottom: 32),
        children: [
          HiveCard(
            color: Hive.primary.withValues(alpha: 0.08),
            borderColor: Hive.primary.withValues(alpha: 0.3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, color: Hive.primary, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Usage access needed',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Android keeps per-app screen time behind a special permission. '
                  'Padhora only reads how many minutes each app was open today.',
                  style: TextStyle(color: Hive.muted, fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _requestAccess,
                  child: const Text('Allow usage access'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'After you allow it, come back to this screen to see today\'s numbers.',
            style: TextStyle(color: Hive.muted, fontSize: 11, height: 1.5),
          ),
        ],
      );
    }

    final split = total == 0 ? 0.0 : study / total;
    final studyFlex = (split * 1000).round().clamp(1, 999).toInt();
    final otherFlex = ((1 - split) * 1000).round().clamp(1, 999).toInt();
    return ListView(
      padding: kPage.copyWith(bottom: 32),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        HiveCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Today', style: TextStyle(color: Hive.muted, fontSize: 11)),
              const SizedBox(height: 4),
              Text(
                hoursLabel(total),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Row(
                  children: [
                    Expanded(
                      flex: studyFlex,
                      child: Container(height: 9, color: Hive.mint),
                    ),
                    Expanded(
                      flex: otherFlex,
                      child: Container(height: 9, color: Hive.danger.withValues(alpha: 0.75)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Figure(
                      value: hoursLabel(study),
                      label: 'allowed apps',
                      color: Hive.mint,
                    ),
                  ),
                  Expanded(
                    child: _Figure(
                      value: hoursLabel(other),
                      label: 'other apps',
                      color: Hive.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                allowedCount == 0
                    ? 'No allowed apps yet. Every minute counts as "other".'
                    : 'Focus-allowed apps are taken out of your distraction time.',
                style: const TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        SectionLabel(
          'Allowed during focus',
          trailing: TextButton(
            onPressed: _chooseApps,
            child: const Text('Change', style: TextStyle(fontSize: 11.5)),
          ),
        ),
        HiveCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              const Icon(Icons.apps_rounded, size: 17, color: Hive.mint),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  allowedCount == 0
                      ? 'Tap any app below to allow it during focus.'
                      : '$allowedCount app${allowedCount == 1 ? '' : 's'} allowed during focus.',
                  style: const TextStyle(fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        SectionLabel(
          'Apps today',
          trailing: Text(
            '${_usage.length} app${_usage.length == 1 ? '' : 's'}',
            style: const TextStyle(color: Hive.muted, fontSize: 10.5),
          ),
        ),
        if (_usage.isEmpty)
          const EmptyState(
            icon: Icons.nights_stay_outlined,
            title: 'No screen time yet',
            message: 'App usage shows here after you use apps on the phone today.',
          )
        else
          HiveCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < _usage.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _AppRow(
                    usage: _usage[i],
                    allowed: HiveScope.of(context).allowedApps.contains(_usage[i].package),
                    onTap: () => _toggleApp(_usage[i].package),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Tap an app to allow or stop allowing it during focus. '
          'Padhora never blocks apps; it only measures time.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 1),
        Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10)),
      ],
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({required this.usage, required this.allowed, required this.onTap});

  final AppUsage usage;
  final bool allowed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              allowed ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 16,
              color: allowed ? Hive.mint : Hive.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                usage.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            Text(
              hoursLabel(usage.minutes),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: allowed ? Hive.mint : Hive.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
