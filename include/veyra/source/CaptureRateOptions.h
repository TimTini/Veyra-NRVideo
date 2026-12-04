#pragma once
#include <algorithm>
#include <cmath>
#include <iterator>
#include <string>
#include <string_view>
#include <vector>

namespace veyra::source {
// Frame-rate rows also carry the rate itself and whether it is a common one (see
// captureVisibleFrameRates); the other menus leave those fields at their defaults.
struct CaptureFormatOption { std::wstring id, label; bool disabled=false, discouraged=false; double fps=0; bool interlaced=false, common=true; };


// The rates people pick. A driver rate counts as one of them within 0.15 %, which also covers
// the 1000/1001 rates cards report instead (59.94 for 60, 29.97 for 30, 119.88 for 120) and
// nominal rates such as 60.00024.
inline bool captureCommonFrameRate(double fps){
    static constexpr double common[]{24,25,30,50,60,100,120,144,165,240};
    return std::any_of(std::begin(common),std::end(common),[fps](double rate){return std::abs(fps-rate)<=rate*0.0015;});
}

// Some drivers list every rate from 1 to 120 fps for each format (logs(18)). The menu shows
// one row per common rate; the rest wait behind 显示全部可用帧率. The selected rate is always
// listed, and a resolution offering no common rate lists everything. Either list runs from the
// highest rate down (signal-following/default rows first; progressive before interlaced).
// `hidden` counts the rows the short list leaves out (0 when there is nothing more to show).
inline std::vector<CaptureFormatOption> captureVisibleFrameRates(const std::vector<CaptureFormatOption>& all,std::wstring_view selected,bool showAll,size_t* hidden=nullptr){
    if(hidden)*hidden=0;
    std::vector<CaptureFormatOption> shown;
    if(std::none_of(all.begin(),all.end(),[](const CaptureFormatOption& option){return option.common;}))shown=all;
    else{
        for(const auto& option:all){
            if(option.id!=selected&&!option.common)continue;
            shown.push_back(option);
        }
        if(hidden)*hidden=all.size()-shown.size();
        if(showAll)shown=all;
    }
    std::stable_sort(shown.begin(),shown.end(),[](const CaptureFormatOption& a,const CaptureFormatOption& b){
        if((a.fps<=0)!=(b.fps<=0))return a.fps<=0;
        if(a.fps!=b.fps)return a.fps>b.fps;
        return !a.interlaced&&b.interlaced;
    });
    return shown;
}
}
