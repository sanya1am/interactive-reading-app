import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'appearance.dart';
import 'strings.dart';
import 'package:provider/provider.dart';

import '../features/account/domain/repositories/account_repository.dart';
import '../features/account/presentation/viewmodels/account_view_model.dart';
import '../features/account/presentation/views/profile_page.dart';
import '../features/library/presentation/viewmodels/library_view_model.dart';
import '../features/library/presentation/views/library_page.dart';
import '../features/ai_analysis/presentation/views/dictionary_page.dart';
import 'di/injection.dart';
import 'theme/app_theme.dart';

class InteractiveReadingApp extends StatelessWidget {
  const InteractiveReadingApp({super.key, this.accountRepository});

  final AccountRepository? accountRepository;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LibraryViewModel>(
          create: (_) => sl.createLibraryViewModel(),
        ),
        ChangeNotifierProvider<AccountViewModel>(
          create: (_) => sl.createAccountViewModel(repository: accountRepository)..load(),
        ),
        ChangeNotifierProxyProvider<AccountViewModel, Appearance>(
          create: (_) => Appearance(sl.preferences, sl.accountRepository.accountRequest),
          update: (_, account, settings) => settings!
            ..bind(accountRepository == null ? account.user?.email : null),
        ),
      ],
      child: Consumer<Appearance>(
        builder: (_, settings, child) => MaterialApp(
          title: 'Interactive Reading',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: settings.theme,
          locale: settings.language == null ? null : Locale(settings.language!),
          supportedLocales: Appearance.supported,
          localeResolutionCallback: Appearance.resolve,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const _MainScreen(),
        ),
      ),
    );
  }
}

class _MainScreen extends StatefulWidget {
  const _MainScreen();

  @override
  State<_MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<_MainScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          const LibraryPage(),
          if (_tabIndex == 1)
            DictionaryPage(repository: sl.dictionary, local: sl.guestDictionary)
          else
            const SizedBox.shrink(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.local_library_outlined),
            selectedIcon: Icon(Icons.local_library),
            label: context.tr('Библиотека'),
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite),
            label: context.tr('Словарь'),
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: context.tr('Профиль'),
          ),
        ],
      ),
    );
  }
}
