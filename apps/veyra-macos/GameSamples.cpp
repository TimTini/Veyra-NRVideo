#include "GameSamples.h"
#include <AudioToolbox/AudioToolbox.h>
#include <algorithm>
using namespace veyra::remoteplay;
namespace {
template<typename T> struct Owned {
    T value = nullptr;
    ~Owned() { if (value) CFRelease(value); }
    Owned() = default;
    Owned(const Owned&) = delete;
    void reset() { if (value) CFRelease(value); value = nullptr; }
};
CMTime timestamp(int64_t t) { return CMTimeMake(t, 10000000); }
bool copyBlock(const void* data, size_t n, Owned<CMBlockBufferRef>& block) {
    return n && CMBlockBufferCreateWithMemoryBlock(nullptr,nullptr,n,nullptr,nullptr,0,n,0,&block.value) == noErr &&
        CMBlockBufferReplaceDataBytes(data,block.value,0,n) == noErr;
}
template<class F> void nalUnits(std::span<const uint8_t> bytes, F visit) {
    size_t begin=0; bool found=false;
    for (size_t i=0;i+2<bytes.size();) {
        size_t prefix=0;
        if (bytes[i]==0 && bytes[i+1]==0) {
            if (bytes[i+2]==1) prefix=3;
            else if (i+3<bytes.size() && bytes[i+2]==0 && bytes[i+3]==1) prefix=4;
        }
        if (!prefix) {++i;continue;}
        if (found && i>begin) visit(bytes.subspan(begin,i-begin));
        i+=prefix;begin=i;found=true;
    }
    if (found && begin<bytes.size()) visit(bytes.subspan(begin));
}
}
struct GameSamples::Impl {
    Owned<CMVideoFormatDescriptionRef> format;
    Owned<CMAudioFormatDescriptionRef> pcm;
    std::vector<uint8_t> vps,sps,pps;
    Codec codec=Codec::H264;
    unsigned channels=0,rate=0;
};
GameSamples::GameSamples():d(std::make_unique<Impl>()){}
GameSamples::~GameSamples()=default;
bool GameSamples::video(const QueuedVideo& frame, int64_t pts, CMSampleBufferRef& result) {
    result=nullptr;
    const auto codec=frame.sample.codec;
    if (codec!=Codec::H264 && codec!=Codec::H265) return false;
    const bool hevc=codec==Codec::H265;
    if (codec!=d->codec) {
        d->format.reset();
        d->vps.clear(); d->sps.clear(); d->pps.clear();
        d->codec=codec;
    }
    std::vector<uint8_t> packet;
    bool changed=false;
    auto append=[&](std::span<const uint8_t> n) {
        if (hevc && n.size()<2) return;
        const unsigned type=hevc ? (n[0]>>1)&63 : n[0]&31;
        auto* param=hevc && type==32 ? &d->vps :
                    type==(hevc ? 33u : 7u) ? &d->sps :
                    type==(hevc ? 34u : 8u) ? &d->pps : nullptr;
        if (param) {
            if (!std::ranges::equal(*param,n)) {param->assign(n.begin(),n.end()); changed=true;}
            return;
        }
        const uint32_t length=CFSwapInt32HostToBig(uint32_t(n.size()));
        const auto* p=reinterpret_cast<const uint8_t*>(&length);
        packet.insert(packet.end(),p,p+4); packet.insert(packet.end(),n.begin(),n.end());
    };
    if(frame.configBefore) nalUnits(frame.configBefore->payload.bytes(),append);
    nalUnits(frame.sample.payload.bytes(),append);
    if (changed || !d->format.value) {
        if (d->sps.empty() || d->pps.empty()) return false;
        if (hevc && d->vps.empty()) return false;
        const uint8_t* params[]={d->vps.data(),d->sps.data(),d->pps.data()};
        const size_t sizes[]={d->vps.size(),d->sps.size(),d->pps.size()};
        d->format.reset();
        const auto status=hevc
            ? CMVideoFormatDescriptionCreateFromHEVCParameterSets(nullptr,3,params,sizes,4,nullptr,&d->format.value)
            : CMVideoFormatDescriptionCreateFromH264ParameterSets(nullptr,2,params+1,sizes+1,4,&d->format.value);
        if (status!=noErr) return false;
    }
    if (packet.empty()) return true;
    Owned<CMBlockBufferRef> block;

    CMSampleTimingInfo timing{kCMTimeInvalid,timestamp(pts),kCMTimeInvalid};
    const size_t size=packet.size();
    if (!copyBlock(packet.data(),size,block) ||
        CMSampleBufferCreateReady(nullptr,block.value,d->format.value,1,1,&timing,1,&size,&result)!=noErr) return false;
    return true;
}
bool GameSamples::audio(const PcmBlock& b, int64_t pts, CMSampleBufferRef& result) {
    result=nullptr;
    if (!b.valid()) return false;
    if (d->channels!=b.channels || d->rate!=b.rate) {
        AudioStreamBasicDescription spec{};
        spec.mSampleRate=b.rate;spec.mFormatID=kAudioFormatLinearPCM;
        spec.mFormatFlags=kAudioFormatFlagIsSignedInteger|kAudioFormatFlagIsPacked;
        spec.mFramesPerPacket=1;spec.mChannelsPerFrame=b.channels;spec.mBitsPerChannel=16;
        spec.mBytesPerPacket=spec.mBytesPerFrame=2*b.channels;
        d->pcm.reset();
        if (CMAudioFormatDescriptionCreate(nullptr,&spec,0,nullptr,0,nullptr,nullptr,&d->pcm.value)!=noErr) return false;
        d->channels=b.channels;d->rate=b.rate;
    }
    Owned<CMBlockBufferRef> block;
    const size_t stride=2*b.channels;
    CMSampleTimingInfo timing{CMTimeMake(1,b.rate),timestamp(pts),kCMTimeInvalid};
    if (!copyBlock(b.samples.data(),b.frames()*stride,block) ||
        CMSampleBufferCreateReady(nullptr,block.value,d->pcm.value,b.frames(),1,&timing,1,&stride,&result)!=noErr) return false;
    return true;
}
