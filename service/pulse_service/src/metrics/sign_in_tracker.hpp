#pragma once

#include "metrics/metric_sample.hpp"

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace pulse {

/// Numbers the sign-ins of this PC (ADR-018 A5).
///
/// Windows reuses session IDs, so an app is recorded for a *sign-in*: a
/// session from the moment it is first seen until its user signs out. The
/// session exists before the user is known (the sign-in screen runs in it),
/// so the owner is added later. Not thread-safe.
class SignInTracker {
 public:
  /// Starts over; the next new sign-in gets `next_id`. Sessions that exist
  /// already count as new, because a change may have been missed.
  void Reset(std::int64_t next_id);

  /// The sign-in of every process, in order. Begins new ones, and ends those
  /// of sessions without any process.
  [[nodiscard]] std::vector<std::int64_t> Assign(
      const std::vector<ProcessUsage>& processes);

  /// Somebody signed in: a session that had an owner before starts over.
  void OnSignedIn(std::uint32_t session_id);
  void OnSignedOut(std::uint32_t session_id);

  struct Unowned {
    std::uint32_t session_id = 0;
    std::int64_t sign_in = 0;
  };
  /// Running sign-ins whose user is not known yet.
  [[nodiscard]] std::vector<Unowned> WithoutOwner() const;
  /// False when the session has ended or belongs to another sign-in by now.
  [[nodiscard]] bool IsRunning(const Unowned& entry) const;
  void SetOwned(const Unowned& entry);

 private:
  struct SignIn {
    std::int64_t id = 0;
    bool owned = false;
  };
  std::int64_t next_id_ = 1;
  std::map<std::uint32_t, SignIn> by_session_;
};

}  // namespace pulse
