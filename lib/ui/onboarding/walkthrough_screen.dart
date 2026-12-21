import 'package:material_ui/material_ui.dart';

class _WalkthroughPage {
  const _WalkthroughPage(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;
}

const _pages = [
  _WalkthroughPage(
    Icons.today,
    'Write it down, move on',
    'Type a task, event or note on Today and press enter. Tap the bullet '
        'when it\'s done. What\'s unfinished waits for you the next day: '
        'move it to today, or drop it. Nothing piles up. Put a day or time in '
        'the text, like "call mum tomorrow 3pm", and it goes there.',
  ),
  _WalkthroughPage(
    Icons.view_timeline_outlined,
    'See your day',
    'On Timeline, tap an empty slot to give something a time. Tasks that '
        'don\'t have a time yet wait above the grid until you place them. '
        'Week shows the next seven days at a glance.',
  ),
  _WalkthroughPage(
    Icons.folder_outlined,
    'Let habits come to you',
    'Make a habit collection and it adds today\'s task each morning, with a '
        'streak and an optional daily reminder. Missed a day? No backlog, '
        'just today.',
  ),
  _WalkthroughPage(
    Icons.lock_outline,
    'It stays on your device',
    'There\'s no account and nothing is sent anywhere. The app saves a backup '
        'each day, and you can export a file any time from the backup button '
        'on Collections.',
  ),
];

/// A short, skippable introduction. Shown once to new users, and any time from
/// the help button on Collections. It pops when finished or skipped.
class WalkthroughScreen extends StatefulWidget {
  const WalkthroughScreen({super.key});

  /// Opens it full screen and completes once it is finished or skipped.
  static Future<void> show(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const WalkthroughScreen(),
    ),
  );

  @override
  State<WalkthroughScreen> createState() => _WalkthroughScreenState();
}

class _WalkthroughScreenState extends State<WalkthroughScreen> {
  final _controller = PageController();
  var _page = 0;

  bool get _isLast => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      Navigator.of(context).pop();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          // Hidden on the last page, where "Get started" is the way out.
          if (!_isLast)
            TextButton(
              key: const Key('walkthroughSkip'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Skip'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  for (final page in _pages)
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 24),
                          Icon(
                            page.icon,
                            size: 72,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            page.title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            page.body,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('walkthroughNext'),
                  onPressed: _next,
                  child: Text(_isLast ? 'Get started' : 'Next'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
