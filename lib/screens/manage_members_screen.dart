import 'package:flutter/material.dart';

import '../models_extra.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ManageMembersScreen extends StatefulWidget {
  const ManageMembersScreen({super.key});

  @override
  State<ManageMembersScreen> createState() => _ManageMembersScreenState();
}

class _ManageMembersScreenState extends State<ManageMembersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HiveScope.of(context).loadMembers();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final me = state.me;
    final isAdmin = me?.isAdmin == true;
    final isOwner = state.section?.isAdmin == true;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Manage members')),
      body: SafeArea(
        top: false,
        child: !isAdmin
            ? const EmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Admins only',
                message: 'Only a section admin can manage members.',
              )
            : RefreshIndicator(
                onRefresh: state.loadMembers,
                color: Hive.primary,
                backgroundColor: Hive.surface,
                child: ListView(
                  padding: kPage.copyWith(bottom: 32),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    HiveCard(
                      color: Hive.blue.withValues(alpha: 0.07),
                      borderColor: Hive.blue.withValues(alpha: 0.28),
                      child: Row(
                        children: [
                          const Icon(Icons.admin_panel_settings_outlined,
                              color: Hive.blue, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${state.members.length} member${state.members.length == 1 ? '' : 's'} in '
                              '${state.section?.name ?? 'your group'}. Promote a classmate to co-admin, remove '
                              'someone, or hand over the group.',
                              style: const TextStyle(
                                  fontSize: 11.5, height: 1.5, color: Hive.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (state.members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: Loader()),
                      )
                    else
                      ...state.members.map((member) => _MemberTile(
                            member: member,
                            isOwner: isOwner,
                            onPromote: () => _role(context, state, member,
                                member.isAdmin ? 'student' : 'admin'),
                            onRemove: () => _remove(context, state, member),
                            onTransfer: () => _transfer(context, state, member),
                          )),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _role(
      BuildContext context, dynamic state, SectionMemberInfo member, String role) async {
    final error = await state.setMemberRole(member.id, role) as String?;
    if (!context.mounted) return;
    showToast(
      context,
      error ?? (role == 'admin' ? '${member.name} is now a co-admin' : '${member.name} is now a student'),
      isError: error != null,
    );
  }

  Future<void> _remove(
      BuildContext context, dynamic state, SectionMemberInfo member) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: Text('Remove ${member.name}?'),
        content: const Text(
            'They leave the group and keep their personal timetable. They can rejoin with a fresh invite.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await state.removeMember(member.id) as String?;
    if (!context.mounted) return;
    showToast(context, error ?? '${member.name} removed from the group', isError: error != null);
  }

  Future<void> _transfer(
      BuildContext context, dynamic state, SectionMemberInfo member) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: Text('Make ${member.name} the group owner?'),
        content: const Text(
            'They become the primary admin and only they can transfer ownership or reset the invite link.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Transfer')),
        ],
      ),
    );
    if (ok != true) return;
    final error = await state.transferOwnership(member.id) as String?;
    if (!context.mounted) return;
    showToast(context, error ?? 'Ownership transferred to ${member.name}', isError: error != null);
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.isOwner,
    required this.onPromote,
    required this.onRemove,
    required this.onTransfer,
  });

  final SectionMemberInfo member;
  final bool isOwner;
  final VoidCallback onPromote;
  final VoidCallback onRemove;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: HiveCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Avatar(name: member.name, size: 38, color: Hive.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (member.isMe) ...[
                        const SizedBox(width: 5),
                        const Pill(label: 'You', color: Hive.muted),
                      ],
                      if (member.isAdmin) ...[
                        const SizedBox(width: 5),
                        const Pill(label: 'Admin', color: Hive.orange),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${member.email} · ${member.points} pts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            if (!member.isMe)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 18, color: Hive.muted),
                color: Hive.surfaceHi,
                onSelected: (value) {
                  switch (value) {
                    case 'promote':
                      onPromote();
                      break;
                    case 'remove':
                      onRemove();
                      break;
                    case 'transfer':
                      onTransfer();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'promote',
                    child: Text(member.isAdmin ? 'Demote to student' : 'Promote to co-admin'),
                  ),
                  if (isOwner)
                    const PopupMenuItem(value: 'transfer', child: Text('Make group owner')),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove from group', style: TextStyle(color: Hive.danger)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
