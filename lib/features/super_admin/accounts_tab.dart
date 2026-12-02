import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/app_user.dart';
import '../../data/models/user_role.dart';
import '../../data/services/edutrack_api.dart';

/// Main admin: accept or reject new accounts; see everyone.
class AccountsTab extends StatefulWidget {
  const AccountsTab({super.key});

  @override
  State<AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<AccountsTab> {
  List<AppUser>? _all;
  String? _error;
  bool _showWaiting = true;
  String _query = '';
  final _busy = <String>{};

  EduTrackApi get _api => context.read<EduTrackApi>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = await _api.accounts();
      if (!mounted) return;
      setState(() {
        _all = all;
        _error = null;
        // Nothing waiting: show everyone.
        if (!all.any((u) => !u.isApproved)) _showWaiting = false;
      });
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(
    AppUser u,
    Future<void> Function() action,
    String done,
  ) async {
    setState(() => _busy.add(u.id));
    try {
      await action();
      _snack(done);
      await _load();
    } on AppException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(u.id));
    }
  }

  Future<void> _reject(AppUser u) async {
    final ok = await ConfirmDialog.show(
      context,
      title: 'Reject ${u.name}?',
      message:
          'The account ${u.email} will be removed. They can register again.',
      confirmLabel: 'Reject',
      destructive: true,
    );
    if (ok && mounted) {
      await _run(u, () => _api.rejectAccount(u.id), '${u.name} rejected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final waiting = [
      for (final u in all ?? const <AppUser>[])
        if (!u.isApproved) u,
    ];
    final q = _query.trim().toLowerCase();
    final everyone = [
      for (final u in all ?? const <AppUser>[])
        if (q.isEmpty ||
            u.name.toLowerCase().contains(q) ||
            u.email.toLowerCase().contains(q) ||
            (u.department?.code.toLowerCase().contains(q) ?? false))
          u,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      body: switch ((all, _error)) {
        (null, final String error) => ErrorState(
          title: 'Couldn\'t load accounts',
          message: error,
          onRetry: _load,
        ),
        (null, _) => Padding(
          padding: const EdgeInsets.all(AppSpace.screen),
          child: SkeletonLoader.list(count: 6),
        ),
        _ => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.screen,
              AppSpace.sm,
              AppSpace.screen,
              AppSpace.xxl,
            ),
            children: [
              Wrap(
                spacing: AppSpace.xs,
                children: [
                  ChoiceChip(
                    label: Text('Waiting · ${waiting.length}'),
                    selected: _showWaiting,
                    onSelected: (_) => setState(() => _showWaiting = true),
                  ),
                  ChoiceChip(
                    label: Text('All accounts · ${all!.length}'),
                    selected: !_showWaiting,
                    onSelected: (_) => setState(() => _showWaiting = false),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              if (_showWaiting) ...[
                if (waiting.isEmpty)
                  const AppCard(
                    child: EmptyState(
                      icon: LucideIcons.userCheck,
                      title: 'Nobody is waiting',
                      message: 'New registrations appear here to accept.',
                    ),
                  )
                else
                  AppTileGroup(
                    children: [
                      for (final u in waiting)
                        _WaitingRow(
                          u,
                          busy: _busy.contains(u.id),
                          onAccept: () => _run(
                            u,
                            () => _api.approveAccount(u.id),
                            '${u.name} accepted',
                          ),
                          onReject: () => _reject(u),
                        ),
                    ],
                  ),
              ] else ...[
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: AppType.body,
                  decoration: const InputDecoration(
                    hintText: 'Search name, email or department',
                    prefixIcon: Icon(
                      LucideIcons.search,
                      size: AppSizes.iconSmall,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                if (everyone.isEmpty)
                  const AppCard(
                    child: Text(
                      'No account matches.',
                      style: AppType.bodySmall,
                    ),
                  )
                else
                  AppTileGroup(
                    children: [
                      for (final u in everyone)
                        AppPersonTile(
                          name: u.name,
                          detail: [
                            u.email,
                            u.department?.code ?? 'No department',
                          ].join(' · '),
                          trailing: _RoleBadge(u),
                        ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      },
    );
  }
}

class _WaitingRow extends StatelessWidget {
  const _WaitingRow(
    this.u, {
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  final AppUser u;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.sm,
        AppSpace.md,
        AppSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MonogramAvatar(u.name),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.name, style: AppType.label),
                    Text(
                      [
                        u.email,
                        u.department?.code ?? 'No department',
                      ].join(' · '),
                      style: AppType.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton.tertiary(
                label: 'Reject',
                onPressed: busy ? null : onReject,
              ),
              const SizedBox(width: AppSpace.xs),
              AppButton(
                label: 'Accept',
                icon: LucideIcons.check,
                loading: busy,
                onPressed: onAccept,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge(this.u);

  final AppUser u;

  @override
  Widget build(BuildContext context) {
    if (!u.isApproved) {
      return const StatusBadge(label: 'Waiting', tone: StatusTone.warning);
    }
    if (!u.isActive) return const StatusBadge(label: 'Disabled');
    return switch (u.role) {
      UserRole.admin => const StatusBadge(
        label: 'Lab admin',
        tone: StatusTone.success,
      ),
      UserRole.teacher => const StatusBadge(label: 'Teacher', showDot: false),
      UserRole.student => const StatusBadge(label: 'Student', showDot: false),
    };
  }
}
