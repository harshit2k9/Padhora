import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../models_extra.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ResourcesScreen extends StatefulWidget {
  const ResourcesScreen({super.key});

  @override
  State<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends State<ResourcesScreen> {
  String _category = 'notes';
  String _query = '';
  String _subject = 'All';
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = HiveScope.of(context);
      if (state.hasGroup) state.loadResources();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final subjects = <String>{
      'All',
      ...state.visibleResources.map((r) => r.subject),
    }.toList()
      ..sort();

    final items = state.visibleResources.where((r) {
      final byCategory = r.category == _category;
      final bySubject = _subject == 'All' || r.subject == _subject;
      final q = _query.trim().toLowerCase();
      final byQuery = q.isEmpty ||
          r.label.toLowerCase().contains(q) ||
          r.subject.toLowerCase().contains(q) ||
          r.fileName.toLowerCase().contains(q);
      return byCategory && bySubject && byQuery;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Resources'),
        actions: [
          if (state.hasGroup)
            IconButton(
              tooltip: 'Upload',
              onPressed: _uploading ? null : () => _upload(context),
              icon: const Icon(Icons.upload_file_rounded),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: state.hasGroup
            ? RefreshIndicator(
                onRefresh: state.loadResources,
                color: Hive.primary,
                backgroundColor: Hive.surface,
                child: ListView(
                  padding: kPage.copyWith(bottom: 32),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    _CategoryTabs(
                      selected: _category,
                      onSelect: (c) => setState(() => _category = c),
                    ),
                    const SizedBox(height: 12),
                    const GroupFilterBar(),
                    if (state.groupIds.length > 1) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Showing files from all ${state.groupIds.length} of your groups.',
                        style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search by title, subject or file name',
                        prefixIcon: Icon(Icons.search_rounded, size: 20),
                      ),
                    ),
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
                        icon: Icons.folder_open_rounded,
                        title: 'No ${_category == 'pyqs' ? 'PYQs' : _category} yet',
                        message:
                            'Upload the first file and your section can find it here: notes, previous year papers and the syllabus.',
                        action: state.hasGroup
                            ? ElevatedButton.icon(
                                onPressed: () => _upload(context),
                                icon: const Icon(Icons.upload_file_rounded, size: 18),
                                label: const Text('Upload a file'),
                              )
                            : null,
                      )
                    else
                      ...items.map((r) => _ResourceTile(
                            item: r,
                            groupName: state.groupNameFor(r.sectionId),
                            onUpvote: () async {
                              await state.toggleResourceUpvote(r);
                            },
                          )),
                  ],
                ),
              )
            : const EmptyState(
                icon: Icons.groups_outlined,
                title: 'Join a group first',
                message:
                    'Resources are shared inside your section. Join a group from More → Your group to see notes and PYQs.',
              ),
      ),
    );
  }

  Future<void> _upload(BuildContext context) async {
    final state = HiveScope.of(context);
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return;
    final file = picked.first;
    final size = file.lengthSync() ?? await file.length() ?? 0;
    if (size > 15 * 1024 * 1024) {
      if (context.mounted) showToast(context, 'Files are limited to 15 MB.', isError: true);
      return;
    }
    final subjectController = TextEditingController();
    final titleController = TextEditingController(text: file.name);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Add resource'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: subjectController,
              decoration: const InputDecoration(hintText: 'Subject (e.g. DBMS)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: titleController,
              decoration: const InputDecoration(hintText: 'Title'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Upload')),
        ],
      ),
    );
    if (confirmed != true || subjectController.text.trim().isEmpty) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      await state.uploadResource(
        subject: subjectController.text,
        category: _category,
        title: titleController.text,
        fileName: file.name,
        bytes: bytes,
        contentType: 'application/octet-stream',
      );
      if (context.mounted) showToast(context, 'Uploaded — shared with your section');
    } catch (e) {
      if (context.mounted) showToast(context, 'Upload failed. Check storage permissions.', isError: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }
}

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    const tabs = {
      'notes': 'Notes',
      'pyqs': 'PYQs',
      'syllabus': 'Syllabus',
    };
    return Row(
      children: [
        for (final entry in tabs.entries)
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(entry.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: EdgeInsets.only(right: entry.key == tabs.keys.last ? 0 : 8),
                padding: const EdgeInsets.symmetric(vertical: 11),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == entry.key ? Hive.primary : Hive.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: selected == entry.key ? Hive.primary : Hive.line,
                  ),
                ),
                child: Text(
                  entry.value,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected == entry.key ? Colors.white : Hive.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ResourceTile extends StatelessWidget {
  const _ResourceTile({
    required this.item,
    required this.onUpvote,
    this.groupName,
  });

  final ResourceItem item;
  final String? groupName;
  final Future<void> Function() onUpvote;

  @override
  Widget build(BuildContext context) {
    final color = Hive.subjectColor(item.subject);
    return HiveCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(Icons.picture_as_pdf_outlined, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${item.subject} · ${item.uploaderName}'
                  '${groupName == null ? '' : ' · $groupName'}'
                  ' · ${prettyDate(item.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => launchUrl(Uri.parse(item.fileUrl)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.download_rounded, size: 13, color: Hive.blue),
                          SizedBox(width: 4),
                          Text('Open',
                              style: TextStyle(fontSize: 11, color: Hive.blue)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      '${item.upvotes} upvote${item.upvotes == 1 ? '' : 's'}',
                      style: const TextStyle(fontSize: 10.5, color: Hive.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onUpvote,
            tooltip: item.upvoted ? 'Remove upvote' : 'Upvote',
            icon: Icon(
              item.upvoted ? Icons.arrow_circle_up_rounded : Icons.arrow_circle_up_outlined,
              color: item.upvoted ? Hive.mint : Hive.muted,
            ),
          ),
        ],
      ),
    );
  }
}
