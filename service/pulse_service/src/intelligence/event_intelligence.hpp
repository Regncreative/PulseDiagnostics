#pragma once

#include "intelligence/explanation_texts.hpp"
#include "pulse_wire.hpp"

#include <map>
#include <string>
#include <vector>

namespace pulse {

enum class Importance : std::int32_t {
  Low = 0,
  Medium = 1,
  High = 2,
  Critical = 3,
};

enum class InsightCategory : std::int32_t {
  General = 0,
  Service = 1,
  Network = 2,
  Com = 3,
  Boot = 4,
  Time = 5,
  Http = 6,
  Crash = 7,
  Power = 8,
  Update = 9,
  Device = 10,
  Driver = 11,
  Security = 12,
  Storage = 13,
};

/// User-facing interpretation of a timeline event (TASK-005).
struct EventInsight {
  std::string title;
  std::string summary;
  /// Empty when not useful — never "No recommendation available."
  std::string recommendation;

  /// The IDs and values the texts above were made from, for the translations
  /// of the app (ADR-017). Empty for a text that Windows wrote.
  std::vector<ipc::ExplanationText> title_texts;
  std::vector<ipc::ExplanationText> summary_texts;
  std::vector<ipc::ExplanationText> recommendation_texts;

  bool action_required = false;
  Importance importance = Importance::Low;
  InsightCategory category = InsightCategory::General;

  /// Appends a text: in English, after a space when there is one already, and
  /// as its ID and values. An empty text adds nothing.
  void AddTitle(const ExplanationTemplate& text,
                std::vector<ipc::ExplanationValue> values = {});
  void AddSummary(const ExplanationTemplate& text,
                  std::vector<ipc::ExplanationValue> values = {});
  void AddRecommendation(const ExplanationTemplate& text,
                         std::vector<ipc::ExplanationValue> values = {});
};

/// Rule-based Event Intelligence Engine.
/// Operates on IPC TimelineEvent fields (provider, win_event_id, message, severity).
/// Independent of Win32 APIs and Flutter.
class EventIntelligence {
 public:
  [[nodiscard]] EventInsight Analyze(const ipc::TimelineEvent& event) const;
};

/// Every text an EventInsight can be made from: ID and English text. The
/// source of shared/explanation_texts/en.json.
[[nodiscard]] std::map<std::string, std::string> AllExplanationTexts();

[[nodiscard]] const char* ImportanceName(Importance value);
[[nodiscard]] const char* InsightCategoryName(InsightCategory value);

}  // namespace pulse
