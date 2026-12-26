import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// The group hub.
///
/// With [gate] set it is the screen a new student lands on right after
/// signing up: there is no section at registration any more, so they search
/// for their group and join it with the invite code/link the section admin
/// shared. Without [gate] it is opened from **More → Your group** to see the
/// invite code and the member list.
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, this.gate = false});

  final bool gate;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _code = TextEditingController();
  final _search = TextEditingController();
  Timer? _debounce;

  List<Section> _results = [];
  bool _searching = false;
  bool _searched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runSearch());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _code.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    if (!mounted) return;
    final state = HiveScope.of(context);
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await state.searchSections(_search.text);
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
        _searched = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = 'Could not load groups. Check your connection.';
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  Future<void> _join(String value, {Section? group}) async {
    final state = HiveScope.of(context);
    final navigator = Navigator.of(context);
    final err = await state.joinSection(value);
    if (!mounted) return;
    if (err != null) {
      showToast(context, err, isError: true);
      return;
    }
    final name = state.section?.name ?? group?.name ?? 'your group';
    showToast(context, 'You joined $name');
    if (!widget.gate) navigator.pop();
  }

  Future<void> _joinWithCode() async {
    FocusScope.of(context).unfocus();
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Paste the invite code your group admin sent.');
      return;
    }
    setState(() => _error = null);
    await _join(_code.text);
  }

  Future<void> _promptJoin(Section group) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: Text('Join ${group.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Groups are invite-only. Paste the invite code from the section admin.',
              style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'Invite code'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Join'),
          ),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    await _join(code, group: group);
  }

  Future<void> _openCreate() async {
    await showHiveSheet(context, const _CreateGroupSheet());
  }

  Future<void> _switchTo(Section group) async {
    final state = HiveScope.of(context);
    final err = await state.switchSection(group);
    if (!mounted) return;
    if (err != null) {
      showToast(context, err, isError: true);
      return;
    }
    showToast(context, 'Switched to ${group.name}');
  }

  Future<void> _leave(Section group) async {
    final state = HiveScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: Text('Leave ${group.name}?'),
        content: const Text(
          'You will stop seeing its timetable, chat, exams and assignments. '
          'Your points and your other groups stay as they are, and you can rejoin '
          'later with the invite code.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await state.leaveSection(group);
    if (!mounted) return;
    showToast(context, err ?? 'You left ${group.name}', isError: err != null);
  }

  Future<void> _resetInvite() async {
    final state = HiveScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Reset invite code?'),
        content: const Text(
          'The old link stops working immediately. Everyone already in the group stays in.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final err = await state.regenerateInviteCode();
    if (!mounted) return;
    showToast(
      context,
      err ?? 'New invite code ready',
      isError: err != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final section = state.section;
    final inGroup = section != null;

    return Scaffold(
      backgroundColor: Hive.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: Row(
                children: [
                  if (!widget.gate)
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                      color: Hive.text,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inGroup ? 'Your groups' : 'Find your group',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          inGroup
                              ? 'Switch between your groups, or share an invite code so classmates can join.'
                              : 'Groups are created by section admins, then joined with an invite code.',
                          style: const TextStyle(color: Hive.muted, fontSize: 12, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  if (widget.gate)
                    IconButton(
                      onPressed: () => state.signOut(),
                      icon: const Icon(Icons.logout, size: 18, color: Hive.muted),
                      tooltip: 'Sign out',
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  if (inGroup) ...[
                    _MyGroups(
                      groups: state.myGroups,
                      busy: state.busy,
                      onSwitch: _switchTo,
                      onLeave: _leave,
                    ),
                    const SizedBox(height: 16),
                    _InviteCard(
                      section: section,
                      isAdmin: section.isAdmin || (state.me?.isAdmin ?? false),
                      onReset: _resetInvite,
                    ),
                    const SizedBox(height: 20),
                    _MemberList(
                      members: state.sectionMembers,
                      myId: state.me?.id,
                    ),
                    const SizedBox(height: 24),
                    const SectionLabel('Join or create another group'),
                  ] else ...[
                    _JoinWithCode(
                      controller: _code,
                      onJoin: _joinWithCode,
                      busy: state.busy,
                    ),
                    if (widget.gate) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: () => state.continueWithoutGroup(),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: const Text('Continue without a group'),
                      ),
                    ],
                    const SizedBox(height: 24),
                    const SectionLabel('Search groups'),
                  ],
                  _SearchBox(
                    controller: _search,
                    onChanged: _onSearchChanged,
                    onSearch: _runSearch,
                    searching: _searching,
                  ),
                  const SizedBox(height: 12),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: const TextStyle(color: Hive.danger, fontSize: 12.5, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_results.isEmpty && _searched && !_searching)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        'No group matches “${_search.text.trim()}”. '
                        'Ask your section admin for the invite code, or create the group yourself.',
                        style: const TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.5),
                      ),
                    )
                  else
                    ..._results.map(
                      (group) => _GroupRow(
                        group: group,
                        // Joining another group never leaves the current one.
                        onTap: group.isMember ? null : () => _promptJoin(group),
                      ),
                    ),
                  const SizedBox(height: 22),
                  if (!inGroup || section.isAdmin || (state.me?.isAdmin ?? false)) ...[
                    _CreateGroupCard(onTap: _openCreate, inGroup: inGroup),
                  ],
                  if (widget.gate) ...[
                    const SizedBox(height: 18),
                    const Text(
                      'You can browse the timetable and set your own alarms without a group, '
                      'but exams, assignments and the group chat belong to one.',
                      style: TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoinWithCode extends StatelessWidget {
  const _JoinWithCode({
    required this.controller,
    required this.onJoin,
    required this.busy,
  });

  final TextEditingController controller;
  final Future<void> Function() onJoin;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2C2358), Color(0xFF1C1736)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Hive.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.link_rounded, color: Hive.primary, size: 18),
              const SizedBox(width: 8),
              const Text(
                'JOIN WITH AN INVITE',
                style: TextStyle(
                  color: Hive.primary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'Paste invite code',
              prefixIcon: Icon(Icons.vpn_key_outlined, size: 18, color: Hive.muted),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: busy ? null : onJoin,
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Text('Join group'),
          ),
        ],
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.onChanged,
    required this.onSearch,
    required this.searching,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onSearch;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      onSubmitted: (_) => onSearch(),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Search by group name or branch',
        prefixIcon: const Icon(Icons.search, size: 19, color: Hive.muted),
        suffixIcon: searching
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : IconButton(
                onPressed: onSearch,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18, color: Hive.muted),
              ),
      ),
    );
  }
}

/// Every group you belong to, with the active one highlighted. Switch or
/// leave from here; joining an extra group happens through the search below.
class _MyGroups extends StatelessWidget {
  const _MyGroups({
    required this.groups,
    required this.busy,
    required this.onSwitch,
    required this.onLeave,
  });

  final List<Section> groups;
  final bool busy;
  final ValueChanged<Section> onSwitch;
  final ValueChanged<Section> onLeave;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('Your groups · ${groups.length}'),
        HiveCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (final group in groups)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: busy || group.isActive ? null : () => onSwitch(group),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Hive.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Icon(Icons.groups_outlined,
                                      size: 17, color: Hive.primary),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        group.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        group.subtitle.isEmpty ? 'Invite only' : group.subtitle,
                                        style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (group.isActive)
                        const Pill(label: 'Active', color: Hive.mint, icon: Icons.check)
                      else
                        TextButton(
                          onPressed: busy ? null : () => onSwitch(group),
                          child: const Text('Switch', style: TextStyle(fontSize: 12)),
                        ),
                      IconButton(
                        onPressed: busy ? null : () => onLeave(group),
                        icon: const Icon(Icons.logout, size: 16, color: Hive.muted),
                        tooltip: group.role == 'admin' && group.isActive
                            ? 'Transfer ownership, then leave'
                            : 'Leave group',
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, this.onTap});

  final Section group;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HiveCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Hive.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.groups_outlined, size: 19, color: Hive.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    group.subtitle.isEmpty ? 'Invite only' : group.subtitle,
                    style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            if (group.isMember)
              const Pill(label: 'Joined', color: Hive.mint, icon: Icons.check)
            else if (onTap != null)
              const Icon(Icons.lock_outline, size: 16, color: Hive.muted),
          ],
        ),
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({
    required this.section,
    required this.isAdmin,
    required this.onReset,
  });

  final Section section;
  final bool isAdmin;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final code = section.inviteCode;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF243A34), Color(0xFF16241F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Hive.mint.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.group_add_outlined, color: Hive.mint, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  section.name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Hive.mint,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Pill(
                label: isAdmin ? 'You are admin' : 'Invite only',
                color: Hive.mint,
              ),
            ],
          ),
          if (section.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              section.description,
              style: const TextStyle(color: Hive.muted, fontSize: 12, height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Hive.mint.withValues(alpha: 0.25)),
            ),
            child: Text(
              code.isEmpty ? '——————' : code,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _InviteAction(
                icon: Icons.vpn_key_outlined,
                label: 'Copy code',
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (!context.mounted) return;
                  showToast(context, 'Invite code copied');
                },
              ),
              const SizedBox(width: 8),
              _InviteAction(
                icon: Icons.ios_share,
                label: 'Copy message',
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: 'Join ${section.name} on Padhora — open the app, sign in, '
                          'then choose "Find your group" and enter invite code $code.',
                    ),
                  );
                  if (!context.mounted) return;
                  showToast(context, 'Invite message copied — paste it in your class group');
                },
              ),
            ],
          ),
          if (isAdmin) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: onReset,
              child: const Row(
                children: [
                  Icon(Icons.refresh, size: 13, color: Hive.muted),
                  SizedBox(width: 6),
                  Text(
                    'Reset invite code',
                    style: TextStyle(color: Hive.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InviteAction extends StatelessWidget {
  const _InviteAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Hive.mint.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: Hive.mint.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Icon(icon, size: 15, color: Hive.mint),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: Hive.mint, fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberList extends StatelessWidget {
  const _MemberList({required this.members, required this.myId});

  final List<Profile> members;
  final String? myId;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('Members · ${members.length}'),
        if (members.isEmpty)
          const Text(
            'No one else has joined yet. Share the invite code to fill the group.',
            style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.5),
          )
        else
          HiveCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final member in members.take(12))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        Avatar(
                          name: member.name,
                          color: colorFromHex(member.color),
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            member.id == myId ? '${member.name} (you)' : member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (member.isAdmin)
                          const Pill(label: 'ADMIN', color: Hive.orange, filled: true),
                      ],
                    ),
                  ),
                if (members.length > 12)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                    child: Text(
                      '+${members.length - 12} more in the group chat',
                      style: const TextStyle(color: Hive.muted, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CreateGroupCard extends StatelessWidget {
  const _CreateGroupCard({required this.onTap, required this.inGroup});

  final VoidCallback onTap;
  final bool inGroup;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      onTap: onTap,
      color: Hive.primary.withValues(alpha: 0.08),
      borderColor: Hive.primary.withValues(alpha: 0.3),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Hive.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.add, size: 18, color: Hive.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inGroup ? 'Create another group' : 'Create a group',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                const Text(
                  'You become its section admin and can publish exams and assignments.',
                  style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 18, color: Hive.muted),
        ],
      ),
    );
  }
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet();

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _section = TextEditingController();
  final _college = TextEditingController();
  final _gradYear = TextEditingController();
  final _description = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _section.dispose();
    _college.dispose();
    _gradYear.dispose();
    _description.dispose();
    super.dispose();
  }

  String get _standardName => standardGroupName(
        section: _section.text,
        college: _college.text,
        gradYear: _gradYear.text,
      );

  int _computedYear() {
    final raw = _gradYear.text.trim().replaceAll(RegExp(r"[^0-9]"), '');
    if (raw.isEmpty) return 1;
    final full = raw.length == 2 ? 2000 + int.parse(raw) : int.parse(raw);
    return (4 - (full - DateTime.now().year)).clamp(1, 5);
  }

  Future<void> _create() async {
    final section = _section.text.trim();
    final college = _college.text.trim();
    final grad = _gradYear.text.trim().replaceAll(RegExp(r"[^0-9]"), '');
    if (section.isEmpty) {
      showToast(context, 'Enter the section (e.g. MCE-2).', isError: true);
      return;
    }
    if (college.isEmpty) {
      showToast(context, 'Enter the college (e.g. DTU).', isError: true);
      return;
    }
    if (grad.isEmpty || grad.length < 2) {
      showToast(context, 'Enter the grad year (e.g. 30 for \'30).', isError: true);
      return;
    }
    final name = _standardName;
    final state = HiveScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final err = await state.createSection(
      name: name,
      branch: college,
      year: _computedYear(),
      description: _description.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _saving = false);
      showToast(context, err, isError: true);
      return;
    }
    showToast(context, '$name created — share its invite code');
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Create a group',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Hive.muted),
              ),
            ],
          ),
          const Text(
            'Groups follow one standard name so students find the right section fast:',
            style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Hive.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Hive.primary.withValues(alpha: 0.3)),
            ),
            child: const Text(
              "Section(MCE-2) - College (DTU) - Grad Year ('30)",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.4),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _section,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Section (e.g. MCE-2)',
              prefixIcon: Icon(Icons.groups_2_outlined, size: 19, color: Hive.muted),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _college,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'College (e.g. DTU)',
              prefixIcon: Icon(Icons.account_balance_outlined, size: 19, color: Hive.muted),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _gradYear,
            keyboardType: TextInputType.number,
            maxLength: 4,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: "Grad year (e.g. 30 for '30)",
              counterText: '',
              prefixIcon: Icon(Icons.school_outlined, size: 19, color: Hive.muted),
            ),
          ),
          const SizedBox(height: 12),
          if (_section.text.trim().isNotEmpty &&
              _college.text.trim().isNotEmpty &&
              _gradYear.text.trim().isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Hive.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Hive.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.preview_outlined, size: 16, color: Hive.mint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _standardName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Hive.mint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _description,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Description (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: _saving ? null : _create,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Text('Create section & become admin'),
          ),
        ],
      ),
    );
  }
}
