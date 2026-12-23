#include "metrics/sign_in_tracker.hpp"

#include "metrics/minute_aggregator.hpp"

#include <set>

namespace pulse {
namespace {

/// Windows runs services in session 0; nobody signs in there.
constexpr std::uint32_t kServicesSession = 0;

}  // namespace

void SignInTracker::Reset(std::int64_t next_id) {
  next_id_ = next_id;
  by_session_.clear();
}

std::vector<std::int64_t> SignInTracker::Assign(
    const std::vector<ProcessUsage>& processes) {
  std::vector<std::int64_t> sign_ins;
  sign_ins.reserve(processes.size());
  std::set<std::uint32_t> seen;
  for (const ProcessUsage& process : processes) {
    if (process.session_id == kServicesSession) {
      sign_ins.push_back(kNoSignIn);
      continue;
    }
    seen.insert(process.session_id);
    const auto [entry, is_new] =
        by_session_.try_emplace(process.session_id, SignIn{next_id_, false});
    if (is_new) ++next_id_;
    sign_ins.push_back(entry->second.id);
  }
  // A sample without any process is a failed reading, not an empty PC.
  if (!processes.empty()) {
    std::erase_if(by_session_, [&seen](const auto& entry) {
      return !seen.contains(entry.first);
    });
  }
  return sign_ins;
}

void SignInTracker::OnSignedIn(std::uint32_t session_id) {
  const auto found = by_session_.find(session_id);
  if (found != by_session_.end() && found->second.owned) {
    by_session_.erase(found);
  }
}

void SignInTracker::OnSignedOut(std::uint32_t session_id) {
  by_session_.erase(session_id);
}

std::vector<SignInTracker::Unowned> SignInTracker::WithoutOwner() const {
  std::vector<Unowned> out;
  for (const auto& [session_id, sign_in] : by_session_) {
    if (!sign_in.owned) out.push_back({session_id, sign_in.id});
  }
  return out;
}

bool SignInTracker::IsRunning(const Unowned& entry) const {
  const auto found = by_session_.find(entry.session_id);
  return found != by_session_.end() && found->second.id == entry.sign_in;
}

void SignInTracker::SetOwned(const Unowned& entry) {
  if (IsRunning(entry)) by_session_.at(entry.session_id).owned = true;
}

}  // namespace pulse
