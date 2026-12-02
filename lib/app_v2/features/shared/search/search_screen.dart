import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/supabase/models/models.dart';
import '../../../core/formatting.dart';
import '../../../routes.dart';
import '../../central_admin/departments/department_tile.dart';
import '../../shared/highlighted_text.dart';
import 'search_providers.dart';

/// One search for every role. [basePath] is the role's search page
/// (Routes.searchOf); results open underneath it, so the guard keeps
/// everyone in their own area.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.basePath = Routes.studentSearch});

  final String basePath;

  static const debounce = Duration(milliseconds: 300);

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _field = TextEditingController();
  Timer? _debounce;
  String _query = '';

  /// Last answer, kept on screen while the next one loads.
  (String, SearchResults)? _last;

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(SearchScreen.debounce, () {
      if (mounted) setState(() => _query = text.trim());
    });
    setState(() {}); // clear button
  }

  void _searchNow(String text) {
    _debounce?.cancel();
    _field.text = text;
    _field.selection = TextSelection.collapsed(offset: text.length);
    setState(() => _query = text.trim());
  }

  void _open(String location) {
    ref.read(recentSearchesProvider.notifier).add(_query);
    FocusScope.of(context).unfocus();
    context.go(location);
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.length >= 2;
    final results = searching ? ref.watch(searchResultsProvider(_query)) : null;
    if (results case AsyncData(:final value)) _last = (_query, value);
    final loading = results != null && results.isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.sm,
              AppSpace.screen,
              AppSpace.xs,
            ),
            child: TextField(
              controller: _field,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (t) {
                _searchNow(t);
                ref.read(recentSearchesProvider.notifier).add(t);
              },
              style: AppType.body,
              decoration: InputDecoration(
                hintText: 'Course code, title, teacher or department',
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: AppSizes.iconSmall,
                ),
                suffixIcon: _field.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(
                          LucideIcons.x,
                          size: AppSizes.iconSmall,
                        ),
                        onPressed: () => _searchNow(''),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 2,
            child: loading ? const LinearProgressIndicator() : null,
          ),
          Expanded(
            child: !searching
                ? _Recent(onPick: _searchNow)
                : switch (results) {
                    AsyncError(:final error) when _last == null => ErrorState(
                      title: 'Search is not available',
                      message: '$error',
                      onRetry: () =>
                          ref.invalidate(searchResultsProvider(_query)),
                    ),
                    _ when _last == null => const SizedBox.shrink(),
                    _ => _Results(
                      query: _last!.$1,
                      results: _last!.$2,
                      basePath: widget.basePath,
                      onOpen: _open,
                    ),
                  },
          ),
        ],
      ),
    );
  }
}

class _Recent extends ConsumerWidget {
  const _Recent({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentSearchesProvider);
    if (recent.isEmpty) {
      return const EmptyState(
        icon: LucideIcons.search,
        title: 'Search the university',
        message:
            'Find a course by code or title, a teacher by name, or a '
            'department.',
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
      children: [
        SectionHeader(
          title: 'Recent searches',
          actionLabel: 'Clear',
          onAction: () => ref.read(recentSearchesProvider.notifier).clear(),
        ),
        AppTileGroup(
          children: [
            for (final r in recent)
              AppListTile(
                dense: true,
                leading: const Icon(
                  LucideIcons.history,
                  size: AppSizes.iconSmall,
                ),
                title: r,
                onTap: () => onPick(r),
              ),
          ],
        ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.query,
    required this.results,
    required this.basePath,
    required this.onOpen,
  });

  final String query;
  final SearchResults results;
  final String basePath;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return EmptyState(
        icon: LucideIcons.searchX,
        title: 'No results for “$query”',
        message:
            'Try a course code like CSE 3101, a few letters of a course '
            'title, or part of a teacher\'s name.',
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.screen,
        0,
        AppSpace.screen,
        AppSpace.xxl,
      ),
      children: [
        if (results.courses.isNotEmpty) ...[
          SectionHeader(title: 'Courses', count: results.courses.length),
          AppTileGroup(
            children: [
              for (final c in results.courses)
                _Hit(
                  leading: DepartmentCodeBox(c.departmentCode ?? ''),
                  title: HighlightedText(
                    '${c.code} · ${c.title}',
                    query: query,
                  ),
                  subtitle: [
                    ?c.departmentCode,
                    '${ordinal(c.semesterNumber)} semester',
                  ].join(' · '),
                  onTap: () => onOpen(Routes.courseIn(basePath, c.id)),
                ),
            ],
          ),
        ],
        if (results.teachers.isNotEmpty) ...[
          SectionHeader(title: 'Teachers', count: results.teachers.length),
          AppTileGroup(
            children: [
              for (final t in results.teachers)
                _Hit(
                  leading: MonogramAvatar(t.name),
                  title: HighlightedText(t.name, query: query),
                  subtitle: [t.designation, ?t.departmentCode].join(' · '),
                  onTap: () => onOpen(Routes.teacherIn(basePath, t.id)),
                ),
            ],
          ),
        ],
        if (results.departments.isNotEmpty) ...[
          SectionHeader(
            title: 'Departments',
            count: results.departments.length,
          ),
          AppTileGroup(
            children: [
              for (final d in results.departments)
                _Hit(
                  leading: DepartmentCodeBox(d.code),
                  title: HighlightedText(d.name, query: query),
                  subtitle: d.code,
                  onTap: () => onOpen(Routes.departmentIn(basePath, d.id!)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// List row whose title is a widget (for highlighting).
class _Hit extends StatelessWidget {
  const _Hit({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget leading;
  final Widget title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm - 2,
          ),
          child: Row(
            children: [
              leading,
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    title,
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppType.caption),
                  ],
                ),
              ),
              const Icon(
                LucideIcons.chevronRight,
                size: AppSizes.iconSmall,
                color: AppPalette.textSubtle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
