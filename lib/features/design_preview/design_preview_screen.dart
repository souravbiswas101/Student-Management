import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_v2/features/shared/app_bottom_nav.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';

/// Hidden screen that shows every design-system piece in one place, for
/// review. Open it by long-pressing the logo on the Login/Register screen.
class DesignPreviewScreen extends StatefulWidget {
  const DesignPreviewScreen({super.key});

  @override
  State<DesignPreviewScreen> createState() => _DesignPreviewScreenState();
}

class _DesignPreviewScreenState extends State<DesignPreviewScreen> {
  String? _semester = '5';
  bool _alarms = true;
  bool _loading = false;
  bool _showSkeleton = true;
  int _navIndex = 0;

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _fakeSave() async {
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openSheet() async {
    final name = TextEditingController();
    final code = TextEditingController();
    String? room;
    final result = await BottomSheetForm.show<String>(
      context,
      title: 'Add lab',
      description: 'Labs can be booked by teachers of this department.',
      submitLabel: 'Add lab',
      fields: [
        AppTextField(
          label: 'Lab name',
          controller: name,
          hint: 'Cognitive Psychology Lab',
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter a lab name' : null,
        ),
        AppTextField(
          label: 'Lab code',
          controller: code,
          hint: 'PSY-L2',
          helper: 'Shown on routines. Letters, numbers and dashes.',
        ),
        AppDropdown<String>(
          label: 'Building',
          optional: true,
          items: const [
            AppDropdownItem('a', 'Academic Building 1'),
            AppDropdownItem('b', 'Academic Building 2'),
            AppDropdownItem('s', 'Science Complex'),
          ],
          onChanged: (v) => room = v,
        ),
      ],
      onSubmit: () async {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (name.text.trim().toLowerCase() == 'error') {
          throw 'A lab with this name already exists.';
        }
        return '${name.text.trim()}${room == null ? '' : ' ($room)'}';
      },
    );
    if (result != null) _snack('Added $result');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Design preview')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.screen,
          AppSpace.lg,
          AppSpace.screen,
          AppSpace.xxl,
        ),
        children: [
          Text('Department of Psychology', style: AppType.display),
          const SizedBox(height: AppSpace.xxs),
          const Text(
            'Faculty of Biological Sciences · 2025–26 session',
            style: AppType.bodySmall,
          ),

          // ---------------------------------------------------------- Colour
          const SectionHeader(title: 'Colour'),
          const Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              _Swatch('Background', AppPalette.background, '#FAFAF7'),
              _Swatch('Surface', AppPalette.surface, '#FFFFFF'),
              _Swatch('Sunken', AppPalette.surfaceSunken, '#F2F1EC'),
              _Swatch('Text', AppPalette.text, '#1C1C1A'),
              _Swatch('Muted', AppPalette.textMuted, '#5F5E5A'),
              _Swatch('Border', AppPalette.border, '#E4E3DD'),
              _Swatch('Accent', AppPalette.accent, '#1F4D3A'),
              _Swatch('Secondary', AppPalette.secondary, '#B7791F'),
            ],
          ),

          // ------------------------------------------------------ Typography
          const SectionHeader(title: 'Type'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TypeRow(
                  'Display 26 · Serif',
                  AppType.display,
                  'Class routine',
                ),
                _TypeRow('Title 20 · Serif', AppType.title, 'Semester 5'),
                _TypeRow(
                  'Heading 16',
                  AppType.heading,
                  'PSY 305 Psychometrics',
                ),
                _TypeRow(
                  'Body 16',
                  AppType.body,
                  'Mid-term exam is on 14 January in Room 302.',
                ),
                _TypeRow('Label 14', AppType.label, 'Dr. Farhana Rahman'),
                _TypeRow(
                  'Body small 14',
                  AppType.bodySmall,
                  'Sunday, 10:00–11:30',
                ),
                _TypeRow('Caption 12', AppType.caption, '3 credits · Theory'),
              ],
            ),
          ),

          // --------------------------------------------------------- Buttons
          const SectionHeader(title: 'Buttons'),
          AppButton(
            label: 'Save routine',
            expand: true,
            loading: _loading,
            onPressed: _fakeSave,
          ),
          const SizedBox(height: AppSpace.xs),
          AppButton.secondary(
            label: 'Upload file',
            icon: LucideIcons.upload,
            expand: true,
            onPressed: () => _snack('Secondary pressed'),
          ),
          const SizedBox(height: AppSpace.xs),
          Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              AppButton.tertiary(
                label: 'See all',
                onPressed: () => _snack('Tertiary pressed'),
              ),
              AppButton.danger(
                label: 'Delete',
                icon: LucideIcons.trash2,
                onPressed: () => _snack('Danger pressed'),
              ),
              const AppButton(label: 'Disabled', onPressed: null),
            ],
          ),

          // ---------------------------------------------------------- Inputs
          const SectionHeader(title: 'Inputs'),
          const AppTextField(
            label: 'University email',
            hint: 'name@university.edu',
            prefixIcon: LucideIcons.mail,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: AppSpace.md),
          const AppTextField(label: 'Password', obscure: true),
          const SizedBox(height: AppSpace.md),
          const AppTextField(
            label: 'Student ID',
            initialValue: '2021-PSY-14',
            errorText: 'ID must look like 2021-PSY-014',
          ),
          const SizedBox(height: AppSpace.md),
          const AppTextField(
            label: 'Note to admin',
            optional: true,
            maxLines: 3,
            helper: 'Visible only to department admins.',
          ),
          const SizedBox(height: AppSpace.md),
          AppDropdown<String>(
            label: 'Semester',
            value: _semester,
            items: [
              for (var i = 1; i <= 8; i++) AppDropdownItem('$i', 'Semester $i'),
            ],
            onChanged: (v) => setState(() => _semester = v),
          ),
          const SizedBox(height: AppSpace.md),
          const AppTextField(
            label: 'Department',
            initialValue: 'Psychology',
            enabled: false,
          ),
          const SizedBox(height: AppSpace.md),
          const InlineAlert(message: 'Wrong email or password.'),
          const SizedBox(height: AppSpace.xs),
          const InlineAlert(
            message: 'Routine has 2 clashes in Room 302.',
            tone: InlineAlertTone.warning,
          ),

          // ----------------------------------------------------------- Cards
          const SectionHeader(title: 'Cards'),
          AppCard(
            onTap: () => _snack('Card tapped'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('PSY 305', style: AppType.caption),
                    ),
                    const StatusBadge(
                      label: 'Ongoing',
                      tone: StatusTone.success,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xxs),
                const Text('Psychometrics', style: AppType.heading),
                const SizedBox(height: AppSpace.sm),
                const Wrap(
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.xxs,
                  children: [
                    _Meta(LucideIcons.clock, '10:00–11:30'),
                    _Meta(LucideIcons.mapPin, 'Room 302'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: const [
              Expanded(
                child: _StatCard(label: 'Students', value: '412'),
              ),
              SizedBox(width: AppSpace.xs),
              Expanded(
                child: _StatCard(label: 'Courses', value: '51'),
              ),
              SizedBox(width: AppSpace.xs),
              Expanded(
                child: _StatCard(label: 'Labs', value: '6'),
              ),
            ],
          ),

          // ------------------------------------------------------ List tiles
          const SectionHeader(title: 'List tiles', count: 5),
          AppTileGroup(
            children: [
              AppNavTile(
                icon: LucideIcons.calendarDays,
                title: 'Class routine',
                subtitle: 'Weekly schedule for all semesters',
                onTap: () => _snack('Routine'),
              ),
              AppNavTile(
                icon: LucideIcons.flaskConical,
                title: 'Lab bookings',
                value: '3 pending',
                onTap: () => _snack('Labs'),
              ),
              AppPersonTile(
                name: 'Nusrat Jahan',
                detail: 'Roll 2021-PSY-014 · Semester 5',
                trailing: const StatusBadge(
                  label: 'Active',
                  tone: StatusTone.success,
                ),
                onTap: () => _snack('Student'),
              ),
              AppPersonTile(
                name: 'Dr. Mahmudul Hasan',
                detail: 'Associate Professor',
                trailing: const StatusBadge(label: 'On leave'),
                onTap: () => _snack('Teacher'),
              ),
              AppSwitchTile(
                title: 'Class alarms',
                subtitle: '10 minutes before each class',
                value: _alarms,
                onChanged: (v) => setState(() => _alarms = v),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          const AppTileGroup(
            children: [
              AppKeyValueTile(label: 'Course code', value: 'PSY 305'),
              AppKeyValueTile(label: 'Credits', value: '3.0'),
              AppKeyValueTile(label: 'Teacher', value: 'Dr. Farhana Rahman'),
            ],
          ),

          // ---------------------------------------------------------- Status
          const SectionHeader(title: 'Status badges'),
          const Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              StatusBadge(label: 'Approved', tone: StatusTone.success),
              StatusBadge(label: 'Pending', tone: StatusTone.warning),
              StatusBadge(label: 'Rejected', tone: StatusTone.danger),
              StatusBadge(label: 'Scheduled', tone: StatusTone.info),
              StatusBadge(label: 'Draft'),
              StatusBadge(label: 'No dot', showDot: false),
            ],
          ),

          // ---------------------------------------------- Bottom navigation
          const SectionHeader(title: 'Bottom navigation'),
          ClipRRect(
            borderRadius: AppRadius.card,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: AppBottomNav(
                currentIndex: _navIndex,
                onSelect: (i) => setState(() => _navIndex = i),
                items: const [
                  BottomNavItem('Dashboard', LucideIcons.layoutDashboard),
                  BottomNavItem('Courses', LucideIcons.bookOpen),
                  BottomNavItem('Routines', LucideIcons.calendarDays),
                  BottomNavItem('Notices', LucideIcons.megaphone),
                  BottomNavItem('More', LucideIcons.ellipsis),
                ],
              ),
            ),
          ),

          // -------------------------------------------------------- Loading
          SectionHeader(
            title: 'Skeleton loader',
            actionLabel: _showSkeleton ? 'Hide' : 'Show',
            onAction: () => setState(() => _showSkeleton = !_showSkeleton),
          ),
          if (_showSkeleton) ...[
            SkeletonLoader.card(),
            const SizedBox(height: AppSpace.xs),
            SkeletonLoader.list(count: 3),
          ],

          // --------------------------------------------------------- States
          const SectionHeader(title: 'Empty state'),
          AppCard(
            child: EmptyState(
              icon: LucideIcons.inbox,
              title: 'No lab requests yet',
              message: 'Requests from teachers will appear here.',
              action: AppButton.secondary(
                label: 'Add lab',
                icon: LucideIcons.plus,
                onPressed: _openSheet,
              ),
            ),
          ),
          const SectionHeader(title: 'Error state'),
          AppCard(
            child: ErrorState(
              details: 'Timeout after 75s (GET /courses)',
              onRetry: () => _snack('Retrying'),
            ),
          ),

          // ------------------------------------------------------- Overlays
          const SectionHeader(title: 'Dialog and sheet'),
          AppButton.secondary(
            label: 'Open confirm dialog',
            expand: true,
            onPressed: () async {
              final ok = await ConfirmDialog.show(
                context,
                title: 'Delete course?',
                message:
                    'PSY 305 and its 4 scheduled classes will be removed. '
                    'This can\'t be undone.',
                confirmLabel: 'Delete',
                destructive: true,
              );
              _snack(ok ? 'Deleted' : 'Kept');
            },
          ),
          const SizedBox(height: AppSpace.xs),
          AppButton.secondary(
            label: 'Open bottom sheet form',
            expand: true,
            onPressed: _openSheet,
          ),
          const SizedBox(height: AppSpace.xs),
          const Text(
            'Type "error" as the lab name to see a submit error.',
            style: AppType.caption,
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, this.hex);

  final String name;
  final Color color;
  final String hex;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: color,
              borderRadius: AppRadius.card,
              border: Border.all(color: AppPalette.border),
            ),
          ),
          const SizedBox(height: AppSpace.xxs),
          Text(name, style: AppType.label),
          Text(hex, style: AppType.caption),
        ],
      ),
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow(this.spec, this.style, this.sample);

  final String spec;
  final TextStyle style;
  final String sample;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            spec,
            style: AppType.caption.copyWith(color: AppPalette.textSubtle),
          ),
          Text(sample, style: style),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppType.caption),
          const SizedBox(height: AppSpace.xxs),
          Text(
            value,
            style: AppType.heading.copyWith(
              fontSize: 20,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppSizes.iconSmall, color: AppPalette.textMuted),
        const SizedBox(width: AppSpace.xs),
        Text(
          text,
          style: AppType.bodySmall.copyWith(fontFeatures: AppType.tabular),
        ),
      ],
    );
  }
}
