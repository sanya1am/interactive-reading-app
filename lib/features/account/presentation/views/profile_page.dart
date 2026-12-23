import 'package:flutter/material.dart';
import '../../../../app/strings.dart';
import '../../../../app/appearance.dart';
import 'package:provider/provider.dart';

import '../../../library/presentation/views/reading_history_page.dart';
import '../viewmodels/account_view_model.dart';
import 'account_form_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> _editProfile(BuildContext context, AccountViewModel account) async {
    final initial = account.user?.displayName ?? '';
    var name = initial;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(dialog.tr('Редактировать профиль')),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: dialog.tr('Отображаемое имя')),
          onChanged: (value) => name = value,
          onFieldSubmitted: (value) => Navigator.pop(dialog, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(dialog.tr('Отмена')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, name.trim()),
            child: Text(dialog.tr('Сохранить')),
          ),
        ],
      ),
    );
    if (context.mounted && result != null && result != initial) {
      await account.updateProfile(result);
    }
  }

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
    final settings = context.watch<Appearance>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Профиль'))),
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
              if (user?.displayName?.isNotEmpty == true)
                Text(user!.displayName!, textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall),
              Text(
                user?.email ?? context.tr('Гостевой режим'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              if (account.busy)
                Center(child: CircularProgressIndicator())
              else if (user == null) ...[
                FilledButton(
                  onPressed: () => _openForm(context, registration: false),
                  child: Text(context.tr('Войти')),
                ),
                OutlinedButton(
                  onPressed: () => _openForm(context, registration: true),
                  child: Text(context.tr('Создать аккаунт')),
                ),
              ] else ...[
                TextButton.icon(
                  onPressed: () => _editProfile(context, account),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(context.tr('Редактировать профиль')),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const ReadingHistoryPage()),
                  ),
                  icon: const Icon(Icons.history),
                  label: Text(context.tr('Книги и история чтения')),
                ),
                OutlinedButton.icon(
                  onPressed: account.signOut,
                  icon: const Icon(Icons.logout),
                  label: Text(context.tr('Выйти')),
                ),
              ],
              const Divider(height: 32),
              DropdownButtonFormField<String>(
                key: ValueKey('language-${settings.language}'),
                initialValue: settings.language ?? 'device',
                decoration: InputDecoration(
                  labelText: context.tr('Язык интерфейса'),
                  prefixIcon: const Icon(Icons.language),
                ),
                items: [
                  DropdownMenuItem(value: 'device', child: Text(context.tr('Как на устройстве'))),
                  const DropdownMenuItem(value: 'ru', child: Text('Русский')),
                  const DropdownMenuItem(value: 'en', child: Text('English')),
                ],
                onChanged: settings.busy ? null : (code) =>
                    settings.change(settings.theme, code == 'device' ? null : code),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<ThemeMode>(
                key: ValueKey(settings.theme),
                initialValue: settings.theme,
                decoration: InputDecoration(
                  labelText: context.tr('Тема'),
                  prefixIcon: const Icon(Icons.contrast),
                ),
                items: [
                  DropdownMenuItem(value: ThemeMode.system, child: Text(context.tr('Системная'))),
                  DropdownMenuItem(value: ThemeMode.light, child: Text(context.tr('Светлая'))),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text(context.tr('Тёмная'))),
                ],
                onChanged: settings.busy ? null : (mode) => settings.change(mode!, settings.language),
              ),
              if (settings.busy) const LinearProgressIndicator(),
              if (settings.failed)
                TextButton(
                  onPressed: settings.sync,
                  child: Text(settings.pending
                      ? context.tr('Настройки сохранены на устройстве. Повторить синхронизацию')
                      : context.tr('Не удалось загрузить настройки. Повторить')),
                ),
              if (account.errorMessage != null)
                Text(context.uiMessage(account.errorMessage!), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
