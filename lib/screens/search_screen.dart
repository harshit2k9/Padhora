import 'package:flutter/material.dart';

import '../models_extra.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'assignments_screen.dart';
import 'chat_screen.dart';
import 'doubts_screen.dart';
import 'exams_screen.dart';
import 'resources_screen.dart';
import 'schedule_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final groups = state.search(_query);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Search timetable, exams, chat, resources…',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        actions: [
          if (_query.isNotEmpty)
            IconButton(
              onPressed: () {
                _controller.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _query.trim().length < 2
            ? const EmptyState(
                icon: Icons.search_rounded,
                title: 'Search everything',
                message:
                    'Find a timetable slot, exam, assignment, chat message, resource or doubt. Type at least two characters.',
              )
            : groups.isEmpty
                ? EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matches for “$_query”',
                    message: 'Try a subject name, a room, a file name or a word from chat.',
                  )
                : ListView(
                    padding: kPage.copyWith(bottom: 32),
                    children: [
                      for (final group in groups) ...[
                        SectionLabel(group.title),
                        HiveCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          child: Column(
                            children: [
                              for (final hit in group.hits.take(8))
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    hit.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    hit.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Hive.muted, fontSize: 10.5),
                                  ),
                                  trailing: const Icon(Icons.chevron_right,
                                      size: 16, color: Hive.muted),
                                  onTap: () => _open(context, hit),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ],
                  ),
      ),
    );
  }

  void _open(BuildContext context, SearchHit hit) {
    final screen = switch (hit.kind) {
      'slot' => const ScheduleScreen(),
      'exam' => const ExamsScreen(),
      'assignment' => const AssignmentsScreen(),
      'message' => const ChatScreen(),
      'resource' => const ResourcesScreen(),
      'doubt' => const DoubtsScreen(),
      _ => null,
    };
    if (screen == null) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}
