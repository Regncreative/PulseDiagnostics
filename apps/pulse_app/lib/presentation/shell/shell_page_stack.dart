import 'package:flutter/widgets.dart';

/// Shows one shell page. A page is built when it is opened for the first time
/// and then stays mounted, so returning to it finds it as it was left.
///
/// With all nine pages built at the start, Pulse used about 11 MB more
/// (docs/architecture/03-flutter-architecture.md, Memory).
///
/// [IndexedStack] hides the other pages but lets their animations run. A
/// single loading spinner on a page nobody opened made the app draw 65 frames
/// a second while idle, so hidden pages have their tickers paused.
class ShellPageStack extends StatefulWidget {
  const ShellPageStack({super.key, required this.index, required this.pages});

  /// Position in [pages] of the page on screen.
  final int index;

  /// Pass the same instances on every build: the pages then do not rebuild
  /// when only [index] changes.
  final List<Widget> pages;

  @override
  State<ShellPageStack> createState() => _ShellPageStackState();
}

class _ShellPageStackState extends State<ShellPageStack> {
  /// Positions of the pages that have been on screen.
  late final Set<int> _opened = {widget.index};

  @override
  void didUpdateWidget(ShellPageStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _opened.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      sizing: StackFit.expand,
      children: [
        for (final (i, page) in widget.pages.indexed)
          _opened.contains(i)
              ? TickerMode(enabled: i == widget.index, child: page)
              : const SizedBox.shrink(),
      ],
    );
  }
}
