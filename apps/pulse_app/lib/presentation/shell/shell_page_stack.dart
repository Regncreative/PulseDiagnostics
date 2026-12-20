import 'package:flutter/widgets.dart';

/// Shows one shell page and keeps the others mounted, so returning to a page
/// finds it as it was left.
///
/// [IndexedStack] hides the other pages but lets their animations run. A
/// single loading spinner on a page nobody opened made the app draw 65 frames
/// a second while idle, so hidden pages have their tickers paused.
class ShellPageStack extends StatelessWidget {
  const ShellPageStack({super.key, required this.index, required this.pages});

  /// Position in [pages] of the page on screen.
  final int index;

  /// Pass the same instances on every build: the pages then do not rebuild
  /// when only [index] changes.
  final List<Widget> pages;

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: index,
      sizing: StackFit.expand,
      children: [
        for (final (i, page) in pages.indexed)
          TickerMode(enabled: i == index, child: page),
      ],
    );
  }
}
