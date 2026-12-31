import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../assistant/local_ai_http.dart';
import '../../../l10n/l10n.dart';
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

  static const String _ollama = 'Ollama';

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final settings = context.watch<SettingsController>();
    final model = assistant.selectedModel;
    final (title, detail) = assistant.showReadyState && model != null
        ? (
            texts.assistantAnswersTitle(model.displayName),
            texts.assistantAnswersDetail(
              assistant.selectedProvider?.displayName(texts) ??
                  texts.assistantAnyProgram,
            ),
          )
        : assistantStateWords(assistant, texts);
    return SettingsFrame(
      title: title,
      detail: detail,
      choices: choices,
      actions: [
        PulseButton(
          label: texts.assistantLookAgain,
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
            PulseHeading(texts.assistantWhereGroup),
            const SizedBox(height: 14),
            SettingRow(
              name: texts.assistantPortTitle(_ollama),
              detail: texts.assistantPortNote(LocalAiLoopback.ollamaDefaultPort),
              control: _PortField(
                name: texts.assistantPortTitle(_ollama),
                port: settings.assistantOllamaPort,
                onSave: settings.setAssistantOllamaPort,
              ),
            ),
            SettingRow(
              name: texts.assistantServerPortTitle,
              detail: texts.assistantServerPortNote(
                LocalAiLoopback.lmStudioDefaultPort,
                LocalAiLoopback.llamaCppDefaultPort,
              ),
              control: _PortField(
                name: texts.assistantServerPortTitle,
                port: settings.assistantLmStudioPort,
                onSave: settings.setAssistantLmStudioPort,
              ),
            ),
            const _KeyRow(),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: [
          PulseHeading(texts.assistantLookedGroup),
          const SizedBox(height: 14),
          for (final line in assistant.providerStatusLines(context.l10n))
            AssistantStatusLine(line),
          Divider(height: 1, color: PulseTokens.stroke),
          const SizedBox(height: 16),
          Text(
            texts.assistantLocalNote,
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
    final texts = context.l10n;
    final port = int.tryParse(_text.text.trim());
    if (port == widget.port) return;
    final isSaved = port != null && await widget.onSave(port);
    if (!mounted) return;
    if (!isSaved) {
      _text.text = '${widget.port}';
      PulseSnack.error(
        context,
        texts.assistantPortInvalid(
          LocalAiLoopback.minPort,
          LocalAiLoopback.maxPort,
        ),
      );
      return;
    }
    PulseSnack.success(context, texts.messageSavedName(widget.name));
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

/// The key the server can ask for. Windows Credential Manager keeps it; it is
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
    final texts = context.l10n;
    final assistant = context.read<AssistantController>();
    final key = await showDialog<String>(
      context: context,
      builder: (_) => const _KeyDialog(),
    );
    if (key == null || key.isEmpty || !mounted) return;
    if (!assistant.tokenStore.write(key)) {
      PulseSnack.error(
        context,
        texts.assistantKeySaveFailed,
      );
      return;
    }
    setState(() => _hasKey = true);
    PulseSnack.success(context, texts.assistantKeySaved);
    assistant.unawaitedRefresh();
  }

  void _remove() {
    final texts = context.l10n;
    final assistant = context.read<AssistantController>();
    if (!assistant.tokenStore.delete()) {
      PulseSnack.error(
        context,
        texts.assistantKeyRemoveFailed,
      );
      return;
    }
    setState(() => _hasKey = false);
    PulseSnack.success(context, texts.assistantKeyRemoved);
    assistant.unawaitedRefresh();
  }

  @override
  Widget build(BuildContext context) => SettingRow(
        name: context.l10n.assistantKeyTitle,
        detail: _hasKey
            ? context.l10n.assistantKeySavedNote
            : context.l10n.assistantKeyMissingNote,
        control: PulseButton(
          label: _hasKey
              ? context.l10n.actionRemove
              : context.l10n.assistantKeyAdd,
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
        title: Text(context.l10n.assistantKeyTitle),
        content: TextField(
          controller: _text,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          autofocus: true,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            hintText: context.l10n.assistantKeyHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.actionCancel),
          ),
          TextButton(onPressed: _save, child: Text(context.l10n.actionSave)),
        ],
      );
}
