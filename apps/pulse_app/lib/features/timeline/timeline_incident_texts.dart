import '../../l10n/l10n.dart';
import 'timeline_incident_engine.dart';

/// What people read about events that belong together.
typedef TimelineIncidentTexts = ({String title, String cause, String nextStep});

/// The texts of the rule [ruleId] in the app's language. The English ones of
/// [TimelineIncidentEngine] are for exports.
TimelineIncidentTexts incidentTexts(
  PulseLocalizations texts,
  String ruleId,
) =>
    switch (ruleId) {
      'app-crash-wer' => (
          title: texts.incidentAppCrashTitle,
          cause: texts.incidentAppCrashCause,
          nextStep: texts.incidentAppCrashNextStep,
        ),
      'blue-screen-restart' => (
          title: texts.incidentBlueScreenTitle,
          cause: texts.incidentBlueScreenCause,
          nextStep: texts.incidentBlueScreenNextStep,
        ),
      'unexpected-shutdown' => (
          title: texts.incidentShutdownTitle,
          cause: texts.incidentShutdownCause,
          nextStep: texts.incidentShutdownNextStep,
        ),
      'service-crash-recover' => (
          title: texts.incidentServiceCrashTitle,
          cause: texts.incidentServiceCrashCause,
          nextStep: texts.incidentServiceCrashNextStep,
        ),
      'display-tdr-4101' => (
          title: texts.incidentDisplayResetTitle,
          cause: texts.incidentDisplayResetCause,
          nextStep: texts.incidentDisplayResetNextStep,
        ),
      // Every rule of the engine is above; a test checks it.
      _ => throw ArgumentError.value(ruleId, 'ruleId', 'has no texts'),
    };
