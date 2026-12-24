#pragma once

#include "collector/collector.hpp"
#include "ipc/ipc_server.hpp"
#include "util/config.hpp"

#include <atomic>
#include <memory>
#include <string>

namespace pulse {

class ServiceCore {
 public:
  bool Initialize(const ServiceConfig& config);
  bool Start();
  void Stop();
  bool IsRunning() const { return running_; }
  void SetRunMode(std::string mode);
  /// SERVICE_CONTROL_SESSIONCHANGE, for the metric history (ADR-018 A5).
  void OnSessionChange(unsigned long event, unsigned long session_id);

 private:
  ServiceConfig config_;
  std::unique_ptr<Collector> collector_;
  std::unique_ptr<IpcServer> ipc_;
  std::atomic<bool> running_{false};
};

int RunConsoleMode(int argc, wchar_t** argv);
int RunServiceMode();
int InstallService();
int UninstallService();
/// Install/update the SCM service (auto-start), start it, wait until RUNNING.
int InstallAndStartService();

/// Start installed service and wait until RUNNING (or fail).
int StartInstalledService();
/// Stop service and wait until STOPPED (or fail).
int StopInstalledService();
/// Stop then start; waits for RUNNING.
int RestartInstalledService();
/// Print machine-readable SCM state to stdout: one of
/// not_installed | stopped | start_pending | stop_pending | running | unknown
int PrintServiceStatus();

}  // namespace pulse
