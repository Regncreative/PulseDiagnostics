import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:pulse/application/live_health_recorder.dart';
import 'package:pulse/application/metric_recording_controller.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/timeline_window_controller.dart';
import 'package:pulse/application/week_history_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';

/// A connected PulseService that has recorded nothing.
class NoHistoryIpc extends PulseIpcClient {
  @override
  Future<MetricRecording> getMetricRecording() async =>
      MetricRecording(enabled: false);
}

/// Disposes [notifier] with the widget tree, which stops its timers.
ChangeNotifierProvider<T> _owned<T extends ChangeNotifier>(T notifier) =>
    ChangeNotifierProvider<T>(create: (_) => notifier, lazy: false);

/// The live readings System Health shows, for a test's MultiProvider. [ipc] has
/// to answer startHealthMonitoring.
Provider<LiveHealthRecorder> liveHealthProvider(PulseIpcClient ipc) =>
    Provider(
      create: (_) => LiveHealthRecorder(ipc: ipc, logger: AppLogger()),
      dispose: (_, recorder) => recorder.dispose(),
      lazy: false,
    );

/// What Timeline, System Health and History need to look at the past, for a test's MultiProvider.
/// Place it after the providers of [session] and [library].
List<SingleChildWidget> historyProviders({
  required PulseIpcClient ipc,
  required TimelineSessionController session,
  required TimelineLibraryController library,
  DateTime Function() clock = DateTime.now,
  void Function(TimelineWindowController window)? onWindow,
}) {
  final logger = AppLogger();
  final recording = MetricRecordingController(ipc: ipc, logger: logger);
  final moment = MomentController(
    ipc: ipc,
    recording: recording,
    library: library,
    logger: logger,
    clock: clock,
  );
  final window = TimelineWindowController(
    ipc: ipc,
    session: session,
    moment: moment,
    logger: logger,
  );
  onWindow?.call(window);
  return [
    _owned(recording),
    _owned(moment),
    _owned(window),
    _owned(
      WeekHistoryController(
        ipc: ipc,
        recording: recording,
        library: library,
        logger: logger,
        clock: clock,
      ),
    ),
  ];
}
