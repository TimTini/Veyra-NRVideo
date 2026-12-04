#include "GameAudioClock.h"
#include <cstdio>
#include <random>

int main() {
    constexpr unsigned seed=2601126;
    constexpr int epochBlocks=360000;
    for (int ppm : {-300,0,300}) for (bool interrupted : {false,true}) {
        std::mt19937 random(seed);
        GameAudioClock clock;
        veyra::remoteplay::PcmBlock block;
        block.rate=48000; block.channels=2; block.samples.resize(960);
        int64_t worst=0;
        for (int i=0;i<2*epochBlocks;++i) {
            const bool afterBreak=interrupted&&i>=epochBlocks;
            const int withinEpoch=afterBreak?i-epochBlocks:i;
            int64_t actual=int64_t(i+1)*100000;
            int64_t host=actual+actual*ppm/1000000+(afterBreak?2500000:0);
            block.firstSample=uint64_t(withinEpoch)*480;
            block.discontinuity=interrupted&&i==epochBlocks;
            block.arrival100ns=host+(i%17?random()%25000:0);
            auto end=clock.observe(block,0)+100000;
            if(withinEpoch>200)worst=std::max<int64_t>(worst,std::abs(clock.fromHost(host)-end));
        }
        printf("seed=%u duration=7200s ppm=%d discontinuities=%d worst_mapping_error_ms=%.3f\n",seed,ppm,interrupted?1:0,worst/10000.0);
        if(worst>20000)return 1;
    }
}
