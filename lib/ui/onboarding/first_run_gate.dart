import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/collection_providers.dart';
import '../../providers/entry_providers.dart';
import '../../providers/settings_providers.dart';
import 'walkthrough_screen.dart';

/// Shows the walkthrough once, on top of [child], to someone opening an empty
/// journal for the first time.
///
/// Anyone who already has entries or collections (an update from an older
/// version, or data restored onto a new device) has no need of an
/// introduction, so they are marked as having seen it without being shown it.
class FirstRunGate extends ConsumerStatefulWidget {
  const FirstRunGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FirstRunGate> createState() => _FirstRunGateState();
}

class _FirstRunGateState extends ConsumerState<FirstRunGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  Future<void> _maybeShow() async {
    final store = ref.read(settingsStoreProvider);
    if (await readOnboardingSeen(store) || !mounted) return;

    final entries = await ref.read(entryRepositoryProvider).watchAll().first;
    final collections = await ref
        .read(collectionRepositoryProvider)
        .watchAll()
        .first;
    if (!mounted) return;

    if (entries.isEmpty && collections.isEmpty) {
      await WalkthroughScreen.show(context);
    }
    // Finished, skipped, backed out of, or not needed: either way, done.
    await markOnboardingSeen(store);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
