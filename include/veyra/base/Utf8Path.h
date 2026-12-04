#pragma once
#include <filesystem>
#include <string>

namespace veyra {
inline std::string utf8Path(const std::filesystem::path& path) {
    const auto text = path.u8string();
    return {reinterpret_cast<const char*>(text.data()), text.size()};
}
}
