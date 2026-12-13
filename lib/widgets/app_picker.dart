import 'package:flutter/material.dart';

import '../services/focus_native.dart';
import '../theme.dart';
import 'common.dart';

/// Lets the student pick which apps are allowed during focus mode.
/// Returns the new set, or null when the sheet is closed without saving.
Future<Set<String>?> showAppPicker(
  BuildContext context,
  Set<String> selected,
) {
  return showHiveSheet<Set<String>>(
    context,
    _AppPickerSheet(selected: selected),
  );
}

class _AppPickerSheet extends StatefulWidget {
  const _AppPickerSheet({required this.selected});

  final Set<String> selected;

  @override
  State<_AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends State<_AppPickerSheet> {
  late final Set<String> _picked = {...widget.selected};
  late final Future<List<DeviceApp>> _apps = FocusNative.installedApps();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.82;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Allowed during focus',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Time in these apps is not counted as distraction.',
                          style: TextStyle(color: Hive.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, _picked),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search apps'),
                onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: [
                  Text(
                    '${_picked.length} chosen',
                    style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                  ),
                  const Spacer(),
                  if (_picked.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(_picked.clear),
                      child: const Text('Clear all'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<DeviceApp>>(
                future: _apps,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: Loader());
                  }
                  final all = snapshot.data ?? const <DeviceApp>[];
                  final apps = all
                      .where((a) =>
                          _query.isEmpty ||
                          a.label.toLowerCase().contains(_query) ||
                          a.package.toLowerCase().contains(_query))
                      .toList();
                  if (apps.isEmpty) {
                    return EmptyState(
                      icon: Icons.apps_rounded,
                      title: all.isEmpty ? 'No app list here' : 'No match',
                      message: all.isEmpty
                          ? 'The installed app list is only available on Android.'
                          : 'No app matches your search.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: apps.length,
                    itemBuilder: (context, i) {
                      final app = apps[i];
                      final checked = _picked.contains(app.package);
                      return CheckboxListTile(
                        value: checked,
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            _picked.add(app.package);
                          } else {
                            _picked.remove(app.package);
                          }
                        }),
                        title: Text(
                          app.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        subtitle: Text(
                          app.package,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Hive.muted, fontSize: 10),
                        ),
                        activeColor: Hive.primary,
                        dense: true,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
