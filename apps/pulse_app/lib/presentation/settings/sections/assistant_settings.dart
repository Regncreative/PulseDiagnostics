import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../assistant/local_ai_http.dart';
import '../../assistant/widgets/assistant_state_words.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_two_columns.dart';
import '../../utils/pulse_snack.dart';
import '../widgets/settings_frame.dart';

/// Where the AI of this PC is found.
///
/// The address is always 127.0.0.1: diagnostic data never leaves this PC, so
/// there is deliberately no field for another one.
class AssistantSettings extends StatelessWidget {
  const AssistantSettings({super.key, required this.choices});

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<AssistantController>();
    final settings = context.watch<SettingsController>();
    final model = assistant.selectedModel;
    final (title, detail) = assistant.showReadyState && model != null
        ? (
            '${model.displayName} answers your questions.',
            'It runs in ${assistant.selectedProvider?.displayName} on this '
                'PC, so nothing leaves it.',
          )
        : assistantStateWords(assistant);
    return SettingsFrame(
      title: title,
      detail: detail,
      choices: choices,
      actions: [
        PulseButton(
          label: 'Look again',
          icon: LucideIcons.refreshCw,
          variant: PulseButtonVariant.secondary,
          loading: assistant.busy,
          onPressed: assistant.busy ? null : assistant.refreshConnection,
        ),
      ],
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PulseHeading('Where Pulse finds it'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Ollama port',
              detail: 'Usually ${LocalAiLoopback.ollamaDefaultPort}',
              control: _PortField(
                name: 'Ollama port',
                port: settings.assistantOllamaPort,
                onSave: settings.setAssistantOllamaPort,
              ),
            ),
            SettingRow(
              name: 'LM Studio port',
              detail: 'Usually ${LocalAiLoopback.lmStudioDefaultPort}',
              control: _PortField(
                name: 'LM Studio port',
                port: settings.assistantLmStudioPort,
                onSave: settings.setAssistantLmStudioPort,
              ),
            ),
            const _KeyRow(),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: [
          const PulseHeading('Where Pulse looked'),
          const SizedBox(height: 14),
          for (final line in assistant.providerStatusLines)
            AssistantStatusLine(line),
          Divider(height: 1, color: PulseTokens.stroke),
          const SizedBox(height: 16),
          Text(
            'Always 127.0.0.1, which is this PC. Other computers and cloud '
            'services cannot be set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: PulseTokens.textTertiary,
                  height: 1.45,
                  letterSpacing: 0,
                ),
          ),
        ],
      ),
    );
  }
}

/// Saves when Enter is pressed or something else is clicked.
class _PortField extends StatefulWidget {
  const _PortField({
    required this.name,
    required this.port,
    required this.onSave,
  });

  static const double _width = 170;
  static const int _digits = 5;

  final String name;
  final int port;

  /// Returns false for a number that cannot be a port.
  final Future<bool> Function(int port) onSave;

  @override
  State<_PortField> createState() => _PortFieldState();
}

class _PortFieldState extends State<_PortField> {
  late final _text = TextEditingController(text: '${widget.port}');

  @override
  void didUpdateWidget(covariant _PortField old) {
    super.didUpdateWidget(old);
    if (old.port != widget.port) _text.text = '${widget.port}';
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final port = int.tryParse(_text.text.trim());
    if (port == widget.port) return;
    final isSaved = port != null && await widget.onSave(port);
    if (!mounted) return;
    if (!isSaved) {
      _text.text = '${widget.port}';
      PulseSnack.error(
        context,
        'Enter a port from ${LocalAiLoopback.minPort} to '
        '${LocalAiLoopback.maxPort}.',
      );
      return;
    }
    PulseSnack.success(context, '${widget.name} saved.');
    context.read<AssistantController>().unawaitedRefresh();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: _PortField._width,
        child: Semantics(
          label: widget.name,
          child: TextField(
            controller: _text,
            decoration: const InputDecoration(
              prefixText: '127.0.0.1 : ',
              isDense: true,
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(_PortField._digits),
            ],
            onSubmitted: (_) => unawaited(_save()),
            onTapOutside: (_) {
              unawaited(_save());
              FocusManager.instance.primaryFocus?.unfocus();
            },
          ),
        ),
      );
}

/// The key LM Studio can ask for. Windows Credential Manager keeps it; it is
/// never written to settings, logs or exports.
class _KeyRow extends StatefulWidget {
  const _KeyRow();

  @override
  State<_KeyRow> createState() => _KeyRowState();
}

class _KeyRowState extends State<_KeyRow> {
  late bool _hasKey =
      context.read<AssistantController>().tokenStore.read() != null;

  Future<void> _add() async {
    final assistant = context.read<AssistantController>();
    final key = await showDialog<String>(
      context: context,
      builder: (_) => const _KeyDialog(),
    );
    if (key == null || key.isEmpty || !mounted) return;
    if (!assistant.tokenStore.write(key)) {
      PulseSnack.error(
        context,
        'Windows could not save the key. Details are in the log of Pulse.',
      );
      return;
    }
    setState(() => _hasKey = true);
    PulseSnack.success(context, 'Key saved.');
    assistant.unawaitedRefresh();
  }

  void _remove() {
    final assistant = context.read<AssistantController>();
    if (!assistant.tokenStore.delete()) {
      PulseSnack.error(
        context,
        'Windows could not remove the key. Details are in the log of Pulse.',
      );
      return;
    }
    setState(() => _hasKey = false);
    PulseSnack.success(context, 'Key removed.');
    assistant.unawaitedRefresh();
  }

  @override
  Widget build(BuildContext context) => SettingRow(
        name: 'LM Studio API key',
        detail: _hasKey
            ? 'Saved in Windows Credential Manager. Never written to '
                'settings, logs or reports.'
            : 'Only needed when “Require API key” is on in LM Studio. '
                'Windows Credential Manager keeps it.',
        control: PulseButton(
          label: _hasKey ? 'Remove' : 'Add key',
          variant: PulseButtonVariant.secondary,
          onPressed: _hasKey ? _remove : _add,
        ),
      );
}

class _KeyDialog extends StatefulWidget {
  const _KeyDialog();

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _text.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: PulseTokens.surfaceElevated,
        title: const Text('LM Studio API key'),
        content: TextField(
          controller: _text,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          autofocus: true,
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(
            hintText: 'Paste the key from LM Studio, Developer',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}
