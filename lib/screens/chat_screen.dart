import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'groups_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  int _lastCount = 0;
  bool _sending = false;
  bool _uploading = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final state = HiveScope.of(context);
    setState(() => _sending = true);
    _controller.clear();
    try {
      await state.sendMessage(text);
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      _controller.text = text;
      showToast(context, 'Message not sent. Check your connection.', isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    final state = HiveScope.of(context);
    if (_uploading) return;
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        showToast(context, 'Could not read that file.', isError: true);
        return;
      }
      if (bytes.length > 15 * 1024 * 1024) {
        showToast(context, 'Keep study material under 15 MB.', isError: true);
        return;
      }
      setState(() => _uploading = true);
      await state.sendFile(
        fileName: file.name,
        bytes: bytes,
        contentType: _contentType(file.extension),
        note: _controller.text.trim(),
      );
      if (!mounted) return;
      _controller.clear();
      _scrollToBottom();
      showToast(context, 'Shared with ${state.chatSection?.name ?? 'your group'}');
    } catch (e) {
      if (!mounted) return;
      showToast(context, 'Upload failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  String _contentType(String? ext) {
    switch (ext?.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'ppt':
      case 'pptx':
        return 'application/vnd.ms-powerpoint';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (state.section == null) return const _NoGroupChat();
    final messages = state.messages;
    final chatSection = state.chatSection;
    final isActiveChat = chatSection?.id == state.me?.sectionId;
    final memberCount = isActiveChat
        ? state.sectionMembers.length
        : (chatSection?.memberCount ?? 0);
    final adminIds = {
      for (final p in state.people)
        if (p.isAdmin) p.id,
    };

    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _scrollToBottom();
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: Hive.gradient,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.groups_rounded, color: Colors.white, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chatSection?.name ?? state.section?.name ?? 'Your section',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          '$memberCount members · live',
                          style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Pill(
                    label: state.isAdminOf(chatSection?.id) ? 'Admin' : 'Student',
                    color: state.isAdminOf(chatSection?.id) ? Hive.orange : Hive.muted,
                    icon: state.isAdminOf(chatSection?.id)
                        ? Icons.verified_outlined
                        : Icons.badge_outlined,
                  ),
                ],
              ),
            ),
            if (state.chatGroups.length > 1)
              _ChatGroupTabs(
                groups: state.chatGroups,
                selectedId: chatSection?.id,
                onSelect: (id) => state.openChat(id),
              ),
            const Divider(height: 1),
            Expanded(
              child: messages.isEmpty
                  ? const EmptyState(
                      icon: Icons.forum_outlined,
                      title: 'Say hello to your section',
                      message:
                          'Share doubts, notes, PYQs and lab files. Everything here is visible only to your section.',
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      itemCount: messages.length,
                      itemBuilder: (context, i) {
                        final m = messages[i];
                        final mine = m.userId == state.me?.id;
                        final showDay = i == 0 ||
                            !_sameDay(messages[i - 1].createdAt, m.createdAt);
                        return Column(
                          children: [
                            if (showDay)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                  prettyDate(m.createdAt),
                                  style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                                ),
                              ),
                            _Bubble(
                              message: m,
                              mine: mine,
                              isAdmin: adminIds.contains(m.userId),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: const BoxDecoration(
                color: Hive.bg2,
                border: Border(top: BorderSide(color: Hive.line)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _CircleAction(
                      icon: _uploading ? null : Icons.attach_file,
                      busy: _uploading,
                      onTap: _attach,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Message ${chatSection?.name ?? 'your section'}…',
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: const BorderSide(color: Hive.line),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: const BorderSide(color: Hive.line),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _send,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: Hive.gradient,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Hive.primary.withValues(alpha: 0.4),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.arrow_upward_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// One chip per group you belong to. Tapping a chip opens that group's chat,
/// so you can read and post in more than one group without switching the app.
class _ChatGroupTabs extends StatelessWidget {
  const _ChatGroupTabs({
    required this.groups,
    required this.selectedId,
    required this.onSelect,
  });

  final List<Section> groups;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        children: [
          for (final group in groups)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(group.name),
                selected: group.id == selectedId,
                onSelected: (_) => onSelect(group.id),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: group.id == selectedId ? Colors.white : Hive.muted,
                ),
                selectedColor: Hive.primary,
                backgroundColor: Hive.surface,
                side: BorderSide(
                  color: group.id == selectedId ? Hive.primary : Hive.line,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown in the Section tab while the student has not joined a group yet.
class _NoGroupChat extends StatelessWidget {
  const _NoGroupChat();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text(
                'Section chat',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.forum_outlined, size: 40, color: Hive.muted),
                      const SizedBox(height: 14),
                      const Text(
                        'Chat lives in a group',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Notes, PYQs and doubts are shared with your section. '
                        'Join a group and this tab fills up.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.5),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const GroupsScreen()),
                        ),
                        child: const Text('Find your group'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.isAdmin});

  final ChatMessage message;
  final bool mine;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final color = colorFromHex(message.authorColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            Avatar(name: message.authorName, color: color, size: 30),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: mine ? Hive.primary : Hive.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(mine ? 16 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 16),
                ),
                border: mine ? null : Border.all(color: Hive.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!mine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            message.authorName,
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (isAdmin) ...[
                            const SizedBox(width: 5),
                            const Pill(label: 'admin', color: Hive.orange),
                          ],
                        ],
                      ),
                    ),
                  if (message.body.isNotEmpty)
                    Text(
                      message.body,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: mine ? Colors.white : Hive.text,
                      ),
                    ),
                  if (message.fileUrl != null) ...[
                    if (message.body.isNotEmpty) const SizedBox(height: 8),
                    _FileChip(
                      name: message.fileName ?? 'Study material',
                      url: message.fileUrl!,
                      mine: mine,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('h:mm a').format(message.createdAt),
                    style: TextStyle(
                      fontSize: 9,
                      color: mine ? Colors.white60 : Hive.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({required this.name, required this.url, required this.mine});

  final String name;
  final String url;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final ext = name.split('.').last.toUpperCase();
    return GestureDetector(
      onTap: () async {
        final uri = Uri.tryParse(url);
        if (uri == null) return;
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!ok && context.mounted) {
          showToast(context, 'Could not open the file.', isError: true);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine ? Colors.white.withValues(alpha: 0.16) : Hive.surfaceHi,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: mine ? Colors.white : Hive.primary,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                ext.length > 4 ? 'FILE' : ext,
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  color: mine ? Hive.primary : Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: mine ? Colors.white : Hive.text,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.open_in_new,
              size: 13,
              color: mine ? Colors.white70 : Hive.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.icon, required this.onTap, this.busy = false});

  final IconData? icon;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Hive.surface,
          shape: BoxShape.circle,
          border: Border.all(color: Hive.line),
        ),
        child: busy
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 19, color: Hive.muted),
      ),
    );
  }
}
