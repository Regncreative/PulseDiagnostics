#pragma once

#include <cstdint>
#include <optional>

namespace pulse {

/// Decides when the live Event Log subscriptions have been idle long enough to
/// close.
///
/// The subscriptions open when the first client turns live monitoring on. The
/// app turns it off whenever the Timeline page is not on screen and when it
/// exits, so closing at once would reopen every channel each time the user
/// switches pages. The timer waits for a quiet period first.
///
/// Not thread-safe; the caller serializes access (IpcServer holds
/// live_lifecycle_mu_).
class LiveIdleTimer {
 public:
  explicit LiveIdleTimer(uint64_t delay_ms) : delay_ms_(delay_ms) {}

  /// Called periodically. Returns true exactly once per idle period: when
  /// subscriptions are open, no client wants live events, and that has lasted
  /// at least the delay. Any client wanting live events, or subscriptions that
  /// are already closed, restart the wait.
  bool ShouldStop(bool any_client_wants_live, bool subscribed,
                  uint64_t now_ms) {
    if (any_client_wants_live || !subscribed) {
      idle_since_ms_.reset();
      return false;
    }
    if (!idle_since_ms_) {
      idle_since_ms_ = now_ms;
      return false;
    }
    if (now_ms - *idle_since_ms_ < delay_ms_) {
      return false;
    }
    idle_since_ms_.reset();
    return true;
  }

  /// A client turned live monitoring on. Restarts the wait even when the
  /// client turned it off again before the next ShouldStop call.
  void Reset() { idle_since_ms_.reset(); }

 private:
  uint64_t delay_ms_;
  std::optional<uint64_t> idle_since_ms_;
};

}  // namespace pulse
