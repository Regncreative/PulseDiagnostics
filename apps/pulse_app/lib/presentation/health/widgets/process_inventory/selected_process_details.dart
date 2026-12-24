import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../application/process_details_loader.dart';
import '../../../../l10n/l10n.dart';
import 'process_detail_panel.dart';
import 'process_inventory_store.dart';

/// [ProcessDetailPanel] for the process selected in [store]. Loads the details
/// when the selection changes and shows nothing without one.
class SelectedProcessDetails extends StatefulWidget {
  const SelectedProcessDetails({
    super.key,
    required this.store,
    this.onClose,
    this.compact = false,
  });

  final ProcessInventoryStore store;

  /// Called after the close button has cleared the selection.
  final VoidCallback? onClose;
  final bool compact;

  @override
  State<SelectedProcessDetails> createState() => _SelectedProcessDetailsState();
}

class _SelectedProcessDetailsState extends State<SelectedProcessDetails> {
  LoadedProcessDetails? _details;
  bool _loading = false;
  LocalText? _error;
  int? _loadedPid;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onInventory);
    _onInventory();
  }

  @override
  void didUpdateWidget(covariant SelectedProcessDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onInventory);
      widget.store.addListener(_onInventory);
      _onInventory();
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onInventory);
    super.dispose();
  }

  void _onInventory() {
    final pid = widget.store.selectedPid;
    if (pid == _loadedPid) return;
    _loadedPid = pid;
    _details = null;
    _error = null;
    _loading = pid != null;
    if (pid != null) unawaited(_load(pid));
  }

  Future<void> _load(int pid) async {
    LoadedProcessDetails? details;
    LocalText? error;
    try {
      details = await context.read<ProcessDetailsLoader>().load(pid);
    } catch (_) {
      error = (texts) => texts.processDetailsUnavailable;
    }
    if (!mounted || _loadedPid != pid) return;
    setState(() {
      _details = details;
      _error = error;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final pid = widget.store.selectedPid;
        final entry = pid == null ? null : widget.store.entry(pid);
        if (entry == null) return const SizedBox.shrink();
        return ProcessDetailPanel(
          entry: entry,
          details: _details?.details,
          access: _details?.access ?? ProcessDetailsAccess.open,
          loading: _loading,
          error: _error,
          compact: widget.compact,
          onClose: () {
            widget.store.select(null);
            widget.onClose?.call();
          },
        );
      },
    );
  }
}
