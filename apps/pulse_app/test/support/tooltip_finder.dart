import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Finds the tooltips with this [message], also those hidden from screen
/// readers.
///
/// `find.byTooltip` of flutter_test 3.50 knows the `Tooltip` of
/// package:flutter/material.dart only. It finds one of material_ui by what
/// screen readers get, and so never one with `excludeFromSemantics: true`.
Finder findTooltip(String message) => find.byWidgetPredicate(
      (widget) => widget is Tooltip && widget.message == message,
      description: 'tooltip "$message"',
    );
