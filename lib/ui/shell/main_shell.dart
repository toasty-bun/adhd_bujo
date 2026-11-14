import 'package:material_ui/material_ui.dart';

import '../collections/collections_screen.dart';
import '../rapid_log/rapid_log_screen.dart';
import '../timeline/timeline_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _screens = [
    RapidLogScreen(),
    TimelineScreen(),
    CollectionsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: 'Today'),
          NavigationDestination(
            icon: Icon(Icons.view_timeline_outlined),
            label: 'Timeline',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            label: 'Collections',
          ),
        ],
      ),
    );
  }
}
