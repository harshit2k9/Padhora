import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../models_extra.dart';
import '../theme.dart';
import '../widgets/common.dart';

class DoubtsScreen extends StatefulWidget {
  const DoubtsScreen({super.key});

  @override
  State<DoubtsScreen> createState() => _DoubtsScreenState();
}

class _DoubtsScreenState extends State<DoubtsScreen> {
  String _subject = 'All';
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = HiveScope.of(context);
      if (state.hasGroup) state.loadDoubts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final subjects = <String>{'All', ...state.visibleDoubts.map((d) => d.subject)}.toList()
      ..sort();
    final q = _query.trim().toLowerCase();
    final items = state.visibleDoubts.where((d) {
      final bySubject = _subject == 'All' || d.subject == _subject;
      final byQuery = q.isEmpty ||
          d.title.toLowerCase().contains(q) ||
          d.body.toLowerCase().contains(q) ||
          d.subject.toLowerCase().contains(q);
      return bySubject && byQuery;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Doubts'),
        actions: [
          if (state.hasGroup)
            IconButton(
              tooltip: 'Ask a doubt',
              onPressed: () => _ask(context),
              icon: const Icon(Icons.add_comment_outlined),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: !state.hasGroup
            ? const EmptyState(
                icon: Icons.groups_outlined,
                title: 'Join a group first',
                message: 'Doubts are answered inside your section. Join a group from More → Your group.',
              )
            : RefreshIndicator(
                onRefresh: state.loadDoubts,
                color: Hive.primary,
                backgroundColor: Hive.surface,
                child: ListView(
                  padding: kPage.copyWith(bottom: 32),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const GroupFilterBar(),
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search doubts',
                        prefixIcon: Icon(Icons.search_rounded, size: 20),
                      ),
                    ),
                    if (state.groupIds.length > 1) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Questions from all ${state.groupIds.length} of your groups. New doubts go to ${state.section?.name ?? 'the open group'}.',
                        style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 32,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final s in subjects)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(s),
                                selected: _subject == s,
                                onSelected: (_) => setState(() => _subject = s),
                                labelStyle: TextStyle(
                                  fontSize: 11,
                                  color: _subject == s ? Colors.white : Hive.muted,
                                ),
                                selectedColor: Hive.primary,
                                backgroundColor: Hive.surface,
                                side: const BorderSide(color: Hive.line),
                                showCheckmark: false,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (items.isEmpty)
                      EmptyState(
                        icon: Icons.forum_outlined,
                        title: 'No doubts yet',
                        message:
                            'Stuck on a topic? Ask here and your section can answer. The best answer can be pinned as accepted.',
                        action: ElevatedButton.icon(
                          onPressed: () => _ask(context),
                          icon: const Icon(Icons.add_comment_outlined, size: 18),
                          label: const Text('Ask a doubt'),
                        ),
                      )
                    else
                      ...items.map((d) => _DoubtCard(
                            doubt: d,
                            answerCount: state.answersFor(d.id).length,
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => DoubtThreadScreen(doubtId: d.id),
                            )),
                          )),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _ask(BuildContext context) async {
    final state = HiveScope.of(context);
    final subject = TextEditingController();
    final title = TextEditingController();
    final body = TextEditingController();
    var imageUrl = '';
    var targetSectionId = state.me?.sectionId;
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Hive.surfaceHi,
          title: const Text('Ask a doubt'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: subject,
                  decoration: const InputDecoration(hintText: 'Subject (e.g. DBMS)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: title,
                  decoration: const InputDecoration(hintText: 'Question title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: body,
                  maxLines: 4,
                  decoration: const InputDecoration(hintText: 'Explain what you tried'),
                ),
                const SizedBox(height: 10),
                Builder(
                  builder: (context) {
                    final groups = state.myGroups.isNotEmpty
                        ? state.myGroups
                        : (state.section == null ? const <Section>[] : [state.section!]);
                    if (groups.length <= 1) return const SizedBox.shrink();
                    return DropdownButtonFormField<int>(
                      value: targetSectionId,
                      decoration: const InputDecoration(labelText: 'Target group'),
                      items: groups
                          .map((g) => DropdownMenuItem<int>(
                                value: g.id,
                                child: Text(g.name),
                              ))
                          .toList(),
                      onChanged: (v) => setDialogState(() => targetSectionId = v),
                    );
                  },
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await FilePicker.pickFiles(type: FileType.image);
                    final file = picked.isEmpty ? null : picked.first;
                    if (file == null) return;
                    final imageBytes = await file.readAsBytes();
                    final path =
                        'doubts/${targetSectionId ?? state.me!.sectionId}/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
                    try {
                      await state.client.storage.from('materials').uploadBinary(
                            path,
                            imageBytes,
                            fileOptions: const FileOptions(contentType: 'image/jpeg'),
                          );
                      imageUrl = state.client.storage.from('materials').getPublicUrl(path);
                      if (context.mounted) setDialogState(() {});
                    } catch (_) {
                      if (context.mounted) {
                        showToast(context, 'Could not attach the image.', isError: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: Text(imageUrl.isEmpty ? 'Attach image (optional)' : 'Image attached ✓'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: subject.text.trim().isEmpty || title.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
    if (created != true) return;
    try {
      await state.askDoubt(
        subject: subject.text,
        title: title.text,
        body: body.text,
        imageUrl: imageUrl.isEmpty ? null : imageUrl,
        sectionId: targetSectionId,
      );
      if (context.mounted) showToast(context, 'Doubt posted');
    } catch (_) {
      if (context.mounted) showToast(context, 'Could not post. Re-run the schema?', isError: true);
    }
  }
}

class _DoubtCard extends StatelessWidget {
  const _DoubtCard({required this.doubt, required this.answerCount, required this.onTap});

  final Doubt doubt;
  final int answerCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final groupName = state.groupNameFor(doubt.sectionId);
    return HiveCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  doubt.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              if (doubt.isResolved)
                const Pill(label: 'Solved', color: Hive.mint, icon: Icons.check_circle_outline),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Pill(label: doubt.subject, color: Hive.subjectColor(doubt.subject)),
              Pill(
                label: '$answerCount answer${answerCount == 1 ? '' : 's'}',
                color: Hive.muted,
                icon: Icons.forum_outlined,
              ),
              Pill(label: doubt.authorName, color: Hive.blue),
              if (groupName != null)
                Pill(label: groupName, color: Hive.primary),
            ],
          ),
        ],
      ),
    );
  }
}

class DoubtThreadScreen extends StatefulWidget {
  const DoubtThreadScreen({super.key, required this.doubtId});

  final String doubtId;

  @override
  State<DoubtThreadScreen> createState() => _DoubtThreadScreenState();
}

class _DoubtThreadScreenState extends State<DoubtThreadScreen> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    Doubt? found;
    for (final d in state.doubts) {
      if (d.id == widget.doubtId) {
        found = d;
        break;
      }
    }
    if (found == null) {
      return const Scaffold(body: Center(child: Loader()));
    }
    final doubt = found;
    final answers = state.answersFor(doubt.id);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(doubt.subject)),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: kPage,
                children: [
                  Text(
                    doubt.title,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.3),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    doubt.body,
                    style: const TextStyle(color: Hive.muted, fontSize: 13, height: 1.55),
                  ),
                  if (doubt.imageUrl != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(doubt.imageUrl!, fit: BoxFit.cover),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Asked by ${doubt.authorName} · ${prettyDate(doubt.createdAt)}',
                    style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                  ),
                  const SizedBox(height: 22),
                  SectionLabel('${answers.length} answer${answers.length == 1 ? '' : 's'}'),
                  if (answers.isEmpty)
                    const Text(
                      'No answers yet. Be the first to help.',
                      style: TextStyle(color: Hive.muted, fontSize: 12.5),
                    )
                  else
                    ...answers.map((answer) {
                      final accepted = doubt.acceptedAnswerId == answer.id;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: accepted ? Hive.mint.withValues(alpha: 0.08) : Hive.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: accepted ? Hive.mint.withValues(alpha: 0.5) : Hive.line,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    answer.authorName,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Hive.blue,
                                    ),
                                  ),
                                ),
                                if (accepted)
                                  const Pill(
                                    label: 'Accepted',
                                    color: Hive.mint,
                                    icon: Icons.verified_rounded,
                                  )
                                else if (state.canAcceptAnswer(doubt))
                                  TextButton(
                                    onPressed: () async {
                                      await state.acceptDoubtAnswer(doubt.id, answer.id);
                                    },
                                    child: const Text('Accept', style: TextStyle(fontSize: 11)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              answer.body,
                              style: const TextStyle(fontSize: 13, height: 1.5),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
              decoration: const BoxDecoration(
                color: Hive.bg2,
                border: Border(top: BorderSide(color: Hive.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Write an answer…'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending
                        ? null
                        : () async {
                            final text = _controller.text.trim();
                            if (text.isEmpty) return;
                            setState(() => _sending = true);
                            try {
                              await state.answerDoubt(doubt.id, text);
                              _controller.clear();
                            } catch (_) {
                              if (context.mounted) {
                                showToast(context, 'Could not post the answer.', isError: true);
                              }
                            } finally {
                              if (mounted) setState(() => _sending = false);
                            }
                          },
                    icon: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
