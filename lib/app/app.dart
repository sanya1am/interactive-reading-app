import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/account/domain/repositories/account_repository.dart';
import '../features/account/presentation/viewmodels/account_view_model.dart';
import '../features/account/presentation/views/profile_page.dart';
import '../features/library/presentation/viewmodels/library_view_model.dart';
import '../features/library/presentation/views/library_page.dart';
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
      ],
      child: MaterialApp(
        title: 'Interactive Reading',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const _MainScreen(),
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
        children: const [LibraryPage(), ProfilePage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.local_library_outlined),
            selectedIcon: Icon(Icons.local_library),
            label: 'Библиотека',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }
}
