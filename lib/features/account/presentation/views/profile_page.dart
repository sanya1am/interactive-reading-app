import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../viewmodels/account_view_model.dart';
import 'account_form_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  void _openForm(BuildContext context, {required bool registration}) {
    context.read<AccountViewModel>().clearError();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountFormPage(registration: registration),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountViewModel>();
    final user = account.user;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: SafeArea(
        child: Center(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                child: const Icon(Icons.person_outline, size: 32),
              ),
              const SizedBox(height: 16),
              Text(
                user?.email ?? 'Гостевой режим',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              if (account.busy)
                const Center(child: CircularProgressIndicator())
              else if (user == null) ...[
                FilledButton(
                  onPressed: () => _openForm(context, registration: false),
                  child: const Text('Войти'),
                ),
                OutlinedButton(
                  onPressed: () => _openForm(context, registration: true),
                  child: const Text('Создать аккаунт'),
                ),
              ] else
                OutlinedButton.icon(
                  onPressed: account.signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Выйти'),
                ),
              if (account.errorMessage != null)
                Text(account.errorMessage!, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
