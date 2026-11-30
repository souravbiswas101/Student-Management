import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/user_role.dart';
import '../../../providers/admin_actions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/user_provider.dart';
import '../../auth/auth_form_header.dart';

/// Admin: every login account of the department (admins, teachers,
/// students) — grant/remove access, reset passwords, add more admins.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final users = context.watch<UserProvider>();
    final me = context.watch<AuthProvider>().currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Accounts & access')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAdminDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add admin'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (final role in UserRole.values) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                '${role.label}s (${users.byRole(role).length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            if (users.byRole(role).isEmpty)
              const Card(child: ListTile(title: Text('No accounts'))),
            for (final u in users.byRole(role))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AccountTile(user: u, isMe: u.id == me?.id),
              ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Teacher accounts are created from the Teachers tab. '
            'Students create their own account from the app.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  static Future<void> _showAdminDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController();
    final email = TextEditingController();
    final password = TextEditingController();
    final actions = context.read<AdminActions>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New admin'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  validator: (v) => Validators.required(v, 'Name'),
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: email,
                  validator: Validators.email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                PasswordField(
                  controller: password,
                  validator: Validators.password,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await runWithFeedback(
        context,
        () => actions.createAdmin(
          name: name.text,
          email: email.text,
          password: password.text,
        ),
        success: 'Admin account created',
      );
    }
    name.dispose();
    email.dispose();
    password.dispose();
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.user, required this.isMe});

  final AppUser user;
  final bool isMe;

  Future<void> _resetPassword(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final password = TextEditingController();
    final actions = context.read<AdminActions>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New password for ${user.name}'),
        content: Form(
          key: formKey,
          child: PasswordField(
            controller: password,
            validator: Validators.password,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await runWithFeedback(
        context,
        () => actions.setPassword(user, password.text),
        success: 'Password changed',
      );
    }
    password.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actions = context.read<AdminActions>();
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: user.role.color.withValues(alpha: 0.15),
          child: Icon(user.role.icon, color: user.role.color),
        ),
        title: Text(isMe ? '${user.name} (you)' : user.name),
        subtitle: Text(
          '${user.email}\n${user.isActive ? 'Access: ON' : 'Access: OFF'}',
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: user.isActive,
              onChanged: isMe
                  ? null
                  : (v) => runWithFeedback(
                      context,
                      () => actions.setAccess(user, v),
                      success: v ? 'Access granted' : 'Access removed',
                    ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Options',
              onSelected: (v) async {
                if (v == 'password') {
                  await _resetPassword(context);
                } else {
                  final ok = await confirmDialog(
                    context,
                    title: 'Delete ${user.name}?',
                    message:
                        'This ${user.role.label.toLowerCase()} account will be removed.',
                  );
                  if (ok && context.mounted) {
                    await runWithFeedback(
                      context,
                      () => actions.deleteAccount(user),
                      success: 'Account deleted',
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'password',
                  child: ListTile(
                    leading: Icon(Icons.key_rounded),
                    title: Text('Change password'),
                  ),
                ),
                if (user.role != UserRole.teacher && !isMe)
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: Colors.red),
                      title: Text('Delete'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
