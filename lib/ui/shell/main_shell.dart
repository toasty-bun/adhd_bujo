import 'package:material_ui/material_ui.dart';

import '../collections/collections_screen.dart';
import '../rapid_log/rapid_log_screen.dart';
import '../timeline/timeline_screen.dart';
import '../week/week_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  late final _screens = [
    const RapidLogScreen(),
    const TimelineScreen(),
    // Choosing a day in Week goes to it on Today.
    WeekScreen(onOpenDay: () => setState(() => _index = 0)),
    const CollectionsScreen(),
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
            icon: Icon(Icons.calendar_view_week_outlined),
            label: 'Week',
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
