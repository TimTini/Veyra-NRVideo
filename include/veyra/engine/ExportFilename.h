#pragma once
#include <filesystem>
#include <string>

namespace veyra::engine {
template<class Unavailable>
std::filesystem::path nextExportPath(const std::filesystem::path& directory,
    const std::filesystem::path& input, const std::filesystem::path& extension, Unavailable unavailable) {
    auto base=directory/input.stem();
    base += "_veyra";
    for (unsigned suffix=0;;++suffix) {
        auto candidate=base;
        if(suffix) candidate += " ("+std::to_string(suffix)+")";
        candidate += extension;
        if(!unavailable(candidate)) return candidate;
    }
}
}
