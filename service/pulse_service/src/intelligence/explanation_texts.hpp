#pragma once

#include <cstddef>
#include <iterator>
#include <string_view>

namespace pulse {

/// An English text of Pulse with the ID its translations are found by
/// (ADR-017).
///
///  - {name} stands for a value: a name, a path or a code, never a piece of a
///    sentence. Other languages need another word order and other endings, so
///    a sentence that differs in more than a value is a text of its own.
///  - An ID never changes its meaning. A text that says something else gets a
///    new ID; an old translation can then never sit on a new statement.
///  - shared/explanation_texts/en.json lists every text for the app.
///    explanation_texts_tests fails when it is out of date and says how to
///    update it.
struct ExplanationTemplate {
  std::string_view id;
  /// Empty: there is nothing to say.
  std::string_view english;
};

/// Every text about events except those of the event rules, which stand next
/// to their rule in event_intelligence.cpp.
inline constexpr ExplanationTemplate kExplanationTexts[] = {
    // --- App crashes (Application Error 1000) ---
    // The summary is one sentence on what happened and one on the file it
    // happened in.
    {"app_crash.title", "{app} Crashed"},

    {"app_crash.after.unspecified_error",
     "{app} closed unexpectedly after an error."},
    {"app_crash.after.unknown_code",
     "{app} closed unexpectedly after an error (code {code})."},
    {"app_crash.after.fatal_exit",
     "{app} closed unexpectedly after a fatal error that made it end itself."},
    {"app_crash.after.breakpoint",
     "{app} closed unexpectedly after reaching a breakpoint, a deliberate stop "
     "that programs use when something goes wrong."},
    {"app_crash.after.memory_access",
     "{app} closed unexpectedly after a memory access error."},
    {"app_crash.after.program_read_error",
     "{app} closed unexpectedly after a read error while loading part of the "
     "program."},
    {"app_crash.after.invalid_handle",
     "{app} closed unexpectedly after using a Windows handle that was no longer "
     "valid."},
    {"app_crash.after.out_of_memory",
     "{app} closed unexpectedly after running out of memory."},
    {"app_crash.after.illegal_instruction",
     "{app} closed unexpectedly after an instruction the processor could not "
     "run."},
    {"app_crash.after.noncontinuable_error",
     "{app} closed unexpectedly after an error it could not continue from."},
    {"app_crash.after.division_by_zero",
     "{app} closed unexpectedly after a division by zero."},
    {"app_crash.after.privileged_instruction",
     "{app} closed unexpectedly after an instruction that only Windows itself "
     "may run."},
    {"app_crash.after.out_of_stack",
     "{app} closed unexpectedly after running out of stack memory."},
    {"app_crash.after.dll_not_found",
     "{app} closed unexpectedly after not finding a DLL file it needs."},
    {"app_crash.after.dll_function_not_found",
     "{app} closed unexpectedly after finding that a DLL file lacks a function "
     "it needs."},
    {"app_crash.after.dll_start_failed",
     "{app} closed unexpectedly after a DLL file failed to start."},
    {"app_crash.after.memory_damaged",
     "{app} closed unexpectedly after finding its memory damaged."},
    {"app_crash.after.fail_fast",
     "{app} closed unexpectedly after a fail-fast stop: it found a serious "
     "problem and ended itself at once."},
    {"app_crash.after.invalid_runtime_value",
     "{app} closed unexpectedly after passing an invalid value to the C runtime "
     "library."},
    {"app_crash.after.callback_error",
     "{app} closed unexpectedly after an unhandled error in code that Windows "
     "called."},
    {"app_crash.after.failed_check",
     "{app} closed unexpectedly after a failed internal check."},
    {"app_crash.after.unverified_signature",
     "{app} closed unexpectedly after Windows could not verify the digital "
     "signature of one of its files."},
    {"app_crash.after.dotnet_exception",
     "{app} closed unexpectedly after an error in its own code that it did not "
     "handle (.NET exception)."},
    {"app_crash.after.dotnet_exception_type",
     "{app} closed unexpectedly after an error in its own code that it did not "
     "handle (.NET exception {exception})."},
    {"app_crash.after.dotnet_file_not_found",
     "{app} closed unexpectedly after not finding a file it needs (.NET "
     "exception {exception})."},
    {"app_crash.after.dotnet_access_denied",
     "{app} closed unexpectedly after Windows denied it access to something, "
     "such as a file (.NET exception {exception})."},
    {"app_crash.after.dotnet_out_of_memory",
     "{app} closed unexpectedly after running out of memory (.NET exception "
     "{exception})."},
    {"app_crash.after.cpp_exception",
     "{app} closed unexpectedly after an error in its own code that it did not "
     "handle (C++ exception)."},

    {"app_crash.file.unknown", "Windows could not tell which file was running."},
    {"app_crash.file.own_program",
     "The error happened in the app's own program file."},
    {"app_crash.file.own_file",
     "The error happened in {file}, one of the app's own files."},
    {"app_crash.file.windows",
     "The error surfaced in {file}, a Windows file. This usually means the app "
     "itself, or something running inside it, caused it."},
    {"app_crash.file.driver",
     "The error happened in {file}, part of a device driver."},
    {"app_crash.file.driver_of_company",
     "The error happened in {file}, part of a device driver from {company}."},
    {"app_crash.file.other_program",
     "The error happened in {file}, a file from another program that was loaded "
     "into the app."},
    {"app_crash.file.other_company",
     "The error happened in {file}, a file from {company} that was loaded into "
     "the app."},
    {"app_crash.file.origin_unknown", "The error happened in {file}."},

    {"app_crash.recommendation.driver",
     "Update or reinstall the driver from the device maker's website."},
    {"app_crash.recommendation.other_program",
     "If {file} shows up in repeated crashes, update or remove the program it "
     "belongs to."},
    {"app_crash.recommendation.memory",
     "Update the app. If several different apps crash with memory errors, test "
     "the memory with Windows Memory Diagnostic and undo any overclock."},
    {"app_crash.recommendation.program_error",
     "Update the app. If it keeps happening, report it to the developer with "
     "the details of this event."},
    {"app_crash.recommendation.missing_file",
     "Repair or reinstall the app so that its files are complete and belong to "
     "the same version."},
    {"app_crash.recommendation.disk_read",
     "Check the health of the drive the app runs from, or the network or USB "
     "drive if it runs from one."},
    {"app_crash.recommendation.processor",
     "Update the app, check that it supports this processor, and undo any CPU "
     "overclock."},
    {"app_crash.recommendation.resources",
     "Update the app. If memory often runs low, close other programs or let "
     "Windows manage the page file size."},

    // --- Apps that stopped responding (Application Hang 1002) ---
    {"app_hang.title", "{app} Stopped Responding"},
    {"app_hang.summary", "{app} stopped responding and was closed."},
    {"app_hang.recommendation",
     "If this repeats, update the app and check its add-ons or plugins."},

    // --- Services (Service Control Manager 7031 / 7034) ---
    {"service_crash.title", "{service} Service Crashed"},
    // For names that already say "service", such as "Print Spooler Service".
    {"service_crash.title_name_only", "{service} Crashed"},
    {"service_crash.summary", "The {service} service stopped unexpectedly."},
    {"service_crash.recovery_action",
     "Windows will take the recovery action set for it, usually a restart."},
    {"service_crash.recommendation",
     "If it keeps happening, update or reinstall the program the service "
     "belongs to."},

    // --- Blue screens (Kernel-Power 41, BugCheck 1001) ---
    // The summary is the stop code, its usual cause and, when there is one,
    // the crash dump.
    {"blue_screen.title_restarted", "Windows Restarted After a Blue Screen"},
    {"blue_screen.title_crashed", "Windows Crashed With a Blue Screen"},
    {"blue_screen.stop_code", "Stop code: {name} ({code})."},
    {"blue_screen.stop_code_without_name", "Stop code: {code}."},
    {"blue_screen.dump_saved", "A crash dump was saved to {path}."},

    {"blue_screen.cause.driver",
     "This is usually caused by a faulty or outdated driver."},
    {"blue_screen.cause.graphics",
     "The graphics driver or graphics card stopped responding."},
    {"blue_screen.cause.memory",
     "Memory contents were corrupted, usually by a driver bug and sometimes by "
     "faulty RAM."},
    {"blue_screen.cause.hardware",
     "The processor or another hardware component reported an error it could not "
     "recover from."},
    {"blue_screen.cause.storage",
     "Windows could not read data it needed from the disk."},
    {"blue_screen.cause.timeout",
     "A driver or device took too long to respond, so Windows stopped to "
     "protect itself."},
    {"blue_screen.cause.system_process",
     "A core Windows process stopped unexpectedly."},
    {"blue_screen.cause.manual",
     "The crash was triggered on purpose, for example by holding the power "
     "button or a debugging shortcut."},

    {"blue_screen.recommendation.unknown_code",
     "Look up this stop code in Microsoft's Bug Check Code Reference and check "
     "recently installed drivers or hardware."},
    {"blue_screen.recommendation.driver",
     "Update or roll back recently installed drivers, especially graphics, "
     "network, audio and storage drivers."},
    {"blue_screen.recommendation.graphics",
     "Update or clean-install the graphics driver, check GPU temperatures and "
     "remove any GPU overclock."},
    {"blue_screen.recommendation.memory",
     "Run Windows Memory Diagnostic and update drivers. If you changed RAM or "
     "memory overclock (XMP/EXPO) settings, try the defaults."},
    {"blue_screen.recommendation.hardware",
     "Remove any overclock, check temperatures and the power supply, and update "
     "the BIOS."},
    {"blue_screen.recommendation.storage",
     "Check the drive's health with the manufacturer's tool or chkdsk, and "
     "check its cables and free space."},
    {"blue_screen.recommendation.timeout",
     "Update chipset, storage and graphics drivers and the BIOS, and check any "
     "recently added devices."},
    {"blue_screen.recommendation.system_process",
     "Check the disk for errors and run sfc /scannow. Recent driver or security "
     "software changes are also common causes."},

    // --- Restarts without a blue screen (Kernel-Power 41) ---
    {"restart.power_button.title", "PC Was Forced Off With the Power Button"},
    {"restart.power_button.summary",
     "The power button was held down to turn the PC off, usually because it had "
     "stopped responding."},
    {"restart.power_button.recommendation",
     "If Windows had frozen, look at the events just before this restart."},
    {"restart.power_loss.title", "PC Lost Power or Stopped Suddenly"},
    {"restart.power_loss.summary",
     "The PC turned off without recording an error. This usually means a power "
     "cut, a drained battery, a faulty or underpowered power supply, "
     "overheating, or a complete freeze."},
    {"restart.power_loss.recommendation",
     "If it repeats, check the power supply and cables, temperatures and any "
     "overclocking. New hardware such as a CPU or graphics card may need a "
     "stronger power supply."},
    // Also follows the summary of a blue screen.
    {"restart.during_sleep",
     "It happened while the PC was going to sleep or waking up."},

    // --- Hardware errors (WHEA-Logger) ---
    {"hardware_error.fatal.title", "Hardware Reported a Fatal Error"},
    {"hardware_error.fatal.summary",
     "A hardware component (processor, memory, a PCIe device or the "
     "motherboard) reported an error it could not fix. Windows usually stops "
     "with a blue screen when this happens."},
    {"hardware_error.fatal.recommendation",
     "Remove any overclock, check temperatures and the power supply, and run "
     "Windows Memory Diagnostic. The event details name the component that "
     "reported it."},
    {"hardware_error.corrected.title", "Hardware Corrected an Error"},
    {"hardware_error.corrected.summary",
     "A hardware component detected an error and fixed it on its own. One is "
     "harmless; many in a short time can point to failing hardware, an unstable "
     "overclock or a loose card."},
    {"hardware_error.corrected.recommendation",
     "Only worth checking if it keeps repeating. The event details name the "
     "component."},

    // --- What woke the PC (Power-Troubleshooter 1) ---
    {"wake.timer.title", "PC Woke Up for a Scheduled Task"},
    {"wake.timer.summary", "A wake timer woke the PC from sleep."},
    // The sentence Windows recorded, in the language of Windows.
    {"wake.timer.reason", "{reason}."},
    {"wake.timer.requested_by", "Requested by: {program}."},
    {"wake.timer.recommendation",
     "If you do not want this, look up the task in Task Scheduler, or turn off "
     "\"Allow wake timers\" in Power Options."},
    {"wake.device.title", "PC Woke Up: {source}"},
    {"wake.device.summary", "Windows reports the wake source as: {source}."},
    {"wake.device.recommendation",
     "If the PC wakes up on its own and this is a device such as a network "
     "adapter, mouse or keyboard, open it in Device Manager and clear \"Allow "
     "this device to wake the computer\" under Power Management."},

    // --- Events without a rule ---
    // "TaskScheduler · Event 201": they still name who logged them and which
    // Event ID to look up (ADR-016, user-added channels). The dot is spelled
    // as UTF-8 bytes; the build has no /utf-8 flag.
    {"unknown_event.title", "{provider} \xC2\xB7 Event {event_id}"},
    {"unknown_event.title_without_id", "{provider} event"},
    {"unknown_event.no_message", "A Windows event was recorded."},

    // --- Test event of the Diagnostics page ---
    {"test_event.title", "Diagnostics test event"},
    {"test_event.summary",
     "Synthetic event generated from Pulse Diagnostics. This was not written to "
     "the Windows Event Log."},
    {"test_event.recommendation",
     "If this appears on Timeline, live IPC push is working."},
};

/// The text with this ID. An ID that is not in kExplanationTexts does not
/// compile.
consteval ExplanationTemplate ExplanationById(std::string_view id) {
  for (const auto& text : kExplanationTexts) {
    if (text.id == id) {
      return text;
    }
  }
  throw "No explanation text has this ID";
}

consteval bool ExplanationIdsAreUnique() {
  constexpr std::size_t kCount = std::size(kExplanationTexts);
  for (std::size_t i = 0; i < kCount; ++i) {
    for (std::size_t j = i + 1; j < kCount; ++j) {
      if (kExplanationTexts[i].id == kExplanationTexts[j].id) {
        return false;
      }
    }
  }
  return true;
}
static_assert(ExplanationIdsAreUnique(), "Two explanation texts share an ID");

}  // namespace pulse
