import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../viewmodels/account_view_model.dart';

class AccountFormPage extends StatefulWidget {
  const AccountFormPage({super.key, required this.registration});

  final bool registration;

  @override
  State<AccountFormPage> createState() => _AccountFormPageState();
}

class _AccountFormPageState extends State<AccountFormPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit(AccountViewModel account) async {
    if (account.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final success = await (widget.registration
        ? account.signUp(_email.text, _password.text)
        : account.signIn(_email.text, _password.text));
    if (mounted && success) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountViewModel>();
    final registration = widget.registration;
    final title = registration ? 'Создать аккаунт' : 'Войти';
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(registration ? 'Регистрация' : 'Вход')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  onDisposeAction: AutofillContextAction.cancel,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: _email,
                        enabled: !account.busy,
                        decoration: const InputDecoration(labelText: 'Email'),
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: (value) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                .hasMatch(value?.trim() ?? '')
                            ? null
                            : 'Введите корректный email',
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        enabled: !account.busy,
                        obscureText: _obscurePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: [
                          registration ? AutofillHints.newPassword : AutofillHints.password,
                        ],
                        textInputAction: registration
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: registration ? null : (_) => _submit(account),
                        decoration: InputDecoration(
                          labelText: 'Пароль',
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword ? 'Показать пароль' : 'Скрыть пароль',
                            onPressed: () => setState(() {
                              _obscurePassword = !_obscurePassword;
                            }),
                            icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Введите пароль';
                          if (registration && value.length < 8) {
                            return 'Минимум 8 символов';
                          }
                          return null;
                        },
                      ),
                      if (registration) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _confirmation,
                          enabled: !account.busy,
                          obscureText: _obscurePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(account),
                          decoration: const InputDecoration(labelText: 'Повторите пароль'),
                          validator: (value) =>
                              value == _password.text ? null : 'Пароли не совпадают',
                        ),
                      ],
                      if (account.errorMessage case final message?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Text(message, style: TextStyle(color: theme.colorScheme.error)),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: account.busy ? null : () => _submit(account),
                        child: Text(account.busy ? 'Подождите…' : title),
                      ),
                      TextButton(
                        onPressed: account.busy ? null : () {
                          account.clearError();
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountFormPage(registration: !registration),
                            ),
                          );
                        },
                        child: Text(registration ? 'Уже есть аккаунт? Войти' : 'Создать аккаунт'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
