import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kinostrain_api/kinostrain_api.dart';

import 'features/catalog/cubit/catalog_cubit.dart';
import 'features/catalog/view/catalog_page.dart';
import 'features/home/cubit/home_cubit.dart';
import 'features/home/view/home_page.dart';

/// Bottom-navigation host.
///
/// Both cubits live here rather than inside the pages, so switching tabs keeps
/// the loaded catalog, its filters and the scroll position intact.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final api = context.read<KinostrainApi>();

    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => HomeCubit(api)..load()),
        BlocProvider(create: (_) => CatalogCubit(api)..start()),
      ],
      child: Scaffold(
        appBar: AppBar(title: Text(_index == 0 ? 'Kinostrain' : 'Каталог')),
        body: IndexedStack(
          index: _index,
          children: const [HomePage(), CatalogPage()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) => setState(() => _index = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Головна',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view_rounded),
              label: 'Каталог',
            ),
          ],
        ),
      ),
    );
  }
}
