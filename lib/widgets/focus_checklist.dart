import 'package:flutter/material.dart';

import '../services/focus_native.dart';
import '../theme.dart';
import 'common.dart';

/// The three Android permissions focus mode needs, with one button each.
/// Shown on the focus screen and on the screen-time screen so a missing
/// permission never looks like a broken feature.
class FocusPermissionsCard extends StatefulWidget {
  const FocusPermissionsCard({super.key});

  @override
  State<FocusPermissionsCard> createState() => _FocusPermissionsCardState();
}

class _FocusPermissionsCardState extends State<FocusPermissionsCard>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _dnd = false;
  bool _blocking = false;
  bool _usage = false;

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
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (!FocusNative.isAndroid) return;
    final dnd = await FocusNative.dndGranted();
    final blocking = await FocusNative.blockingGranted();
    final usage = await FocusNative.usageAccessGranted();
    if (!mounted) return;
    setState(() {
      _dnd = dnd;
      _blocking = blocking;
      _usage = usage;
      _loading = false;
    });
  }

  Future<void> _ask(Future<void> Function() open, String message) async {
    await open();
    if (!mounted) return;
    showToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    if (!FocusNative.isAndroid) return const SizedBox.shrink();
    final ready = [_dnd, _blocking, _usage].where((v) => v).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          'Permissions',
          trailing: Text(
            _loading ? 'Checking…' : '$ready of 3 ready',
            style: const TextStyle(color: Hive.muted, fontSize: 10.5),
          ),
        ),
        HiveCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              _PermissionRow(
                icon: Icons.do_not_disturb_on_rounded,
                color: Hive.pink,
                title: 'Do Not Disturb access',
                ready: _dnd,
                hint: 'Mutes alerts while you focus.',
                onAsk: _loading
                    ? null
                    : () => _ask(
                          FocusNative.requestDndAccess,
                          'Turn on Padhora in Do Not Disturb access, then come back.',
                        ),
              ),
              const Divider(height: 1),
              _PermissionRow(
                icon: Icons.block_rounded,
                color: Hive.orange,
                title: 'Close other apps',
                ready: _blocking,
                hint: 'Closes apps that are not allowed during focus.',
                onAsk: _loading
                    ? null
                    : () => _ask(
                          FocusNative.requestBlockingAccess,
                          'Turn on Padhora focus blocking, then come back.',
                        ),
              ),
              const Divider(height: 1),
              _PermissionRow(
                icon: Icons.bar_chart_rounded,
                color: Hive.blue,
                title: 'Usage access',
                ready: _usage,
                hint: 'Reads how many minutes each app was open.',
                onAsk: _loading
                    ? null
                    : () => _ask(
                          FocusNative.requestUsageAccess,
                          'Allow usage access for Padhora, then come back.',
                        ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.ready,
    required this.hint,
    required this.onAsk,
  });

  final IconData icon;
  final Color color;
  final String title;
  final bool ready;
  final String hint;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 17, color: ready ? Hive.mint : color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 1),
                Text(
                  ready ? 'Ready' : hint,
                  style: TextStyle(
                    color: ready ? Hive.mint : Hive.muted,
                    fontSize: 10.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (ready)
            const Icon(Icons.check_circle_rounded, size: 18, color: Hive.mint)
          else
            TextButton(
              onPressed: onAsk,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: const Text('Allow', style: TextStyle(fontSize: 11.5)),
            ),
        ],
      ),
    );
  }
}
