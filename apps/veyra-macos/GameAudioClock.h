#pragma once
#include "veyra/remoteplay/Types.h"
#include "veyra/sink/ArrivalClockMapping.h"
#include <cmath>

// Map estimated host video time to the audio sample timeline. Packet arrival
// jitter is filtered by the same bounded mapping used for capture on Windows.
class GameAudioClock {
    veyra::sink::ArrivalClockMapping mapping;
    int64_t offset=0,anchor=0;
    uint64_t first=0;
    bool initialized=false;
public:
    int64_t observe(const veyra::remoteplay::PcmBlock& b,int64_t origin) {
        const int64_t duration=int64_t(b.frames())*10000000/b.rate;
        if(!initialized || b.discontinuity || b.firstSample<first) {
            mapping.reset();first=b.firstSample;
            anchor=std::max<int64_t>(0,b.arrival100ns-origin-duration);initialized=true;
        }
        const int64_t pts=anchor+int64_t(b.firstSample-first)*10000000/b.rate;
        offset=std::llround(10000*mapping.observe((b.arrival100ns-origin)/10000.0,(pts+duration)/10000.0));
        return pts;
    }
    int64_t fromHost(int64_t elapsed)const{return elapsed-offset;}
};
