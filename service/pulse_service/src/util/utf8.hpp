#pragma once

#include <cstddef>
#include <string_view>

namespace pulse {

/// The start of a UTF-8 text, at most max_bytes long. A character that does
/// not fit completely is left out.
[[nodiscard]] inline std::string_view Utf8Prefix(std::string_view text,
                                                 std::size_t max_bytes) {
  if (text.size() <= max_bytes) {
    return text;
  }
  std::size_t end = max_bytes;
  // Bytes 10xxxxxx continue a character that started before them.
  while (end > 0 && (static_cast<unsigned char>(text[end]) & 0xC0) == 0x80) {
    --end;
  }
  return text.substr(0, end);
}

}  // namespace pulse
