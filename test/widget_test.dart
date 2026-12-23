import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:interactive_reading_app/app/app.dart';
import 'package:interactive_reading_app/app/di/injection.dart';
import 'package:interactive_reading_app/features/account/data/repositories/demo_account_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final platform = TestWidgetsFlutterBinding.instance.platformDispatcher;
    platform.localesTestValue = const [Locale('ru')];
    addTearDown(platform.clearLocalesTestValue);
    SharedPreferences.setMockInitialValues({});
    await sl.init();
    await sl.preferences.clear();
  });

  Widget app() => InteractiveReadingApp(
    accountRepository: DemoAccountRepository(enabled: true),
  );

  testWidgets('device locale, Russian fallback and profile preferences', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('My library'), findsOneWidget);
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    await tester.pumpAndSettle();
    expect(find.text('Моя библиотека'), findsOneWidget);
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Как на устройстве').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(find.text('Guest mode'), findsOneWidget);
    await tester.tap(find.text('System').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('Guest mode'))).brightness, Brightness.dark);
  });

  testWidgets('Library page shows empty state', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Моя библиотека'), findsOneWidget);
    expect(find.text('Библиотека пуста'), findsOneWidget);
    expect(find.text('Добавить книгу'), findsOneWidget);
  });

  testWidgets('Guest can register, sign out, and sign in from profile', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    expect(find.text('Гостевой режим'), findsOneWidget);

    await tester.tap(find.text('Создать аккаунт'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'reader@example.test');
    await tester.enterText(fields.at(1), 'test-password');
    await tester.enterText(fields.at(2), 'different');
    await tester.tap(find.widgetWithText(FilledButton, 'Создать аккаунт'));
    await tester.pumpAndSettle();
    expect(find.text('Пароли не совпадают'), findsOneWidget);

    await tester.enterText(fields.at(2), 'test-password');
    await tester.tap(find.widgetWithText(FilledButton, 'Создать аккаунт'));
    await tester.pumpAndSettle();
    expect(find.text('reader@example.test'), findsOneWidget);

    await tester.tap(find.text('Редактировать профиль'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Reader');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Reader'), findsOneWidget);
    await tester.ensureVisible(find.text('Выйти'));
    await tester.tap(find.text('Выйти'));
    await tester.pumpAndSettle();
    expect(find.text('Гостевой режим'), findsOneWidget);

    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), 'reader@example.test');
    await tester.enterText(fields.at(1), 'test-password');
    final signIn = find.widgetWithText(FilledButton, 'Войти');
    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text('reader@example.test'), findsOneWidget);
  });
}
