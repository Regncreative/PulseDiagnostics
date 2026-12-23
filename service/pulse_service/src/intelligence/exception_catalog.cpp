#include "intelligence/exception_catalog.hpp"

#include <cstdio>

namespace pulse {
namespace {

// Exception codes seen in Application Error 1000 events. Values and names come
// from ntstatus.h (Windows SDK), the debugger's Specific Exceptions table
// (learn.microsoft.com/windows-hardware/drivers/debugger/specific-exceptions),
// __fastfail (learn.microsoft.com/cpp/intrinsics/fastfail), the delay-load
// exceptions (learn.microsoft.com/cpp/build/reference/error-handling-and-notification)
// and the IIS crash guide for 0xE0434352. The cause is the usual culprit, not
// a diagnosis.
constexpr ExceptionInfo kExceptions[] = {
    {0x40000015, "STATUS_FATAL_APP_EXIT",
     ExplanationById("app_crash.after.fatal_exit"),
     ExceptionCause::ProgramError},
    {0x80000003, "STATUS_BREAKPOINT",
     ExplanationById("app_crash.after.breakpoint"),
     ExceptionCause::ProgramError},
    {0xC0000005, "STATUS_ACCESS_VIOLATION",
     ExplanationById("app_crash.after.memory_access"),
     ExceptionCause::Memory},
    {0xC0000006, "STATUS_IN_PAGE_ERROR",
     ExplanationById("app_crash.after.program_read_error"),
     ExceptionCause::DiskRead},
    {0xC0000008, "STATUS_INVALID_HANDLE",
     ExplanationById("app_crash.after.invalid_handle"),
     ExceptionCause::ProgramError},
    {0xC0000017, "STATUS_NO_MEMORY",
     ExplanationById("app_crash.after.out_of_memory"),
     ExceptionCause::Resources},
    {0xC000001D, "STATUS_ILLEGAL_INSTRUCTION",
     ExplanationById("app_crash.after.illegal_instruction"),
     ExceptionCause::Processor},
    {0xC0000025, "STATUS_NONCONTINUABLE_EXCEPTION",
     ExplanationById("app_crash.after.noncontinuable_error"),
     ExceptionCause::ProgramError},
    {0xC000008E, "STATUS_FLOAT_DIVIDE_BY_ZERO",
     ExplanationById("app_crash.after.division_by_zero"),
     ExceptionCause::ProgramError},
    {0xC0000094, "STATUS_INTEGER_DIVIDE_BY_ZERO",
     ExplanationById("app_crash.after.division_by_zero"),
     ExceptionCause::ProgramError},
    {0xC0000096, "STATUS_PRIVILEGED_INSTRUCTION",
     ExplanationById("app_crash.after.privileged_instruction"),
     ExceptionCause::Processor},
    {0xC00000FD, "STATUS_STACK_OVERFLOW",
     ExplanationById("app_crash.after.out_of_stack"),
     ExceptionCause::Resources},
    {0xC0000135, "STATUS_DLL_NOT_FOUND",
     ExplanationById("app_crash.after.dll_not_found"),
     ExceptionCause::MissingFile},
    {0xC0000139, "STATUS_ENTRYPOINT_NOT_FOUND",
     ExplanationById("app_crash.after.dll_function_not_found"),
     ExceptionCause::MissingFile},
    {0xC0000142, "STATUS_DLL_INIT_FAILED",
     ExplanationById("app_crash.after.dll_start_failed"),
     ExceptionCause::ProgramError},
    {0xC0000374, "STATUS_HEAP_CORRUPTION",
     ExplanationById("app_crash.after.memory_damaged"),
     ExceptionCause::Memory},
    // Also the code of every user-mode __fastfail since Windows 8.
    {0xC0000409, "STATUS_STACK_BUFFER_OVERRUN",
     ExplanationById("app_crash.after.fail_fast"),
     ExceptionCause::ProgramError},
    {0xC0000417, "STATUS_INVALID_CRUNTIME_PARAMETER",
     ExplanationById("app_crash.after.invalid_runtime_value"),
     ExceptionCause::ProgramError},
    {0xC000041D, "STATUS_FATAL_USER_CALLBACK_EXCEPTION",
     ExplanationById("app_crash.after.callback_error"),
     ExceptionCause::ProgramError},
    {0xC0000420, "STATUS_ASSERTION_FAILURE",
     ExplanationById("app_crash.after.failed_check"),
     ExceptionCause::ProgramError},
    {0xC0000428, "STATUS_INVALID_IMAGE_HASH",
     ExplanationById("app_crash.after.unverified_signature"),
     ExceptionCause::MissingFile},
    {0xC0000602, "STATUS_FAIL_FAST_EXCEPTION",
     ExplanationById("app_crash.after.fail_fast"),
     ExceptionCause::ProgramError},
    // VcppException(ERROR_SEVERITY_ERROR, ERROR_MOD_NOT_FOUND / _PROC_NOT_FOUND).
    {0xC06D007E, "VcppException(ERROR_MOD_NOT_FOUND)",
     ExplanationById("app_crash.after.dll_not_found"),
     ExceptionCause::MissingFile},
    {0xC06D007F, "VcppException(ERROR_PROC_NOT_FOUND)",
     ExplanationById("app_crash.after.dll_function_not_found"),
     ExceptionCause::MissingFile},
    {0xE0434352, "CLR exception",
     ExplanationById("app_crash.after.dotnet_exception"),
     ExceptionCause::ProgramError},
    {0xE0434F4D, "STATUS_CLR_EXCEPTION",
     ExplanationById("app_crash.after.dotnet_exception"),
     ExceptionCause::ProgramError},
    {0xE06D7363, "STATUS_CPP_EH_EXCEPTION",
     ExplanationById("app_crash.after.cpp_exception"),
     ExceptionCause::ProgramError},
};

}  // namespace

const ExceptionInfo* FindException(std::uint32_t code) {
  for (const auto& info : kExceptions) {
    if (info.code == code) {
      return &info;
    }
  }
  return nullptr;
}

ExplanationTemplate ExceptionCauseRecommendation(ExceptionCause cause) {
  switch (cause) {
    case ExceptionCause::Memory:
      return ExplanationById("app_crash.recommendation.memory");
    case ExceptionCause::ProgramError:
      return ExplanationById("app_crash.recommendation.program_error");
    case ExceptionCause::MissingFile:
      return ExplanationById("app_crash.recommendation.missing_file");
    case ExceptionCause::DiskRead:
      return ExplanationById("app_crash.recommendation.disk_read");
    case ExceptionCause::Processor:
      return ExplanationById("app_crash.recommendation.processor");
    case ExceptionCause::Resources:
      return ExplanationById("app_crash.recommendation.resources");
  }
  return {};
}

std::string FormatExceptionCode(std::uint32_t code) {
  char buffer[16];
  std::snprintf(buffer, sizeof(buffer), "0x%08X", code);
  return buffer;
}

}  // namespace pulse
