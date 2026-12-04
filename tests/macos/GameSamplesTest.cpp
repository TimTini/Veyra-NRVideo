#include "GameSamples.h"
#include <VideoToolbox/VideoToolbox.h>
#include <atomic>
#include <cstdio>
#include <string_view>
#include <vector>
extern "C" {
#include <libavformat/avformat.h>
#include <libavcodec/bsf.h>
#include <libavutil/opt.h>
}
using namespace veyra::remoteplay;
struct DecodeCount { std::atomic<int> pictures{0}, errors{0}; };
static void decoded(void* opaque,void*,OSStatus status,VTDecodeInfoFlags,CVImageBufferRef image,CMTime,CMTime) {
    auto& count=*static_cast<DecodeCount*>(opaque);
    if(status||!image||CVPixelBufferGetWidth(image)==0) ++count.errors;
    else ++count.pictures;
}
int main(int argc,char** argv) {
    if(argc<2 || argc>4)return 2;
    const bool hevc = argc>=3 && std::string_view(argv[2])=="hevc";
    const bool recover = argc==4 && std::string_view(argv[3])=="--recover";
    AVFormatContext* input=nullptr;
    if(avformat_open_input(&input,argv[1],av_find_input_format(hevc ? "hevc" : "h264"),nullptr)<0)return 1;
    AVBSFContext* filter=nullptr;
    if (av_bsf_alloc(av_bsf_get_by_name("extract_extradata"),&filter)<0 ||
        avcodec_parameters_copy(filter->par_in,input->streams[0]->codecpar)<0 ||
        av_opt_set_int(filter->priv_data,"remove",1,0)<0 || av_bsf_init(filter)<0) return 1;
    GameSamples samples;
    VideoIngress ingress;
    ingress.begin(1);
    VTDecompressionSessionRef session=nullptr;
    DecodeCount count;
    auto* packet=av_packet_alloc();
    int sent=0, received=0, skipped=0, epochs=0;
    auto flush=[&] {
        if (!session) return;
        VTDecompressionSessionFinishDelayedFrames(session);
        VTDecompressionSessionWaitForAsynchronousFrames(session);
        VTDecompressionSessionInvalidate(session);CFRelease(session);
        session=nullptr;
    };
    while(av_read_frame(input,packet)>=0) {
        if (av_bsf_send_packet(filter,packet)<0 || av_bsf_receive_packet(filter,packet)<0) return 1;
        const auto now=int64_t(received++)*10000000/60;
        VideoSample video{};
        video.generation=1; video.width=1280; video.height=720; video.arrival100ns=now;
        video.codec=hevc ? Codec::H265 : Codec::H264;
        size_t configSize=0;
        if (const auto* configBytes=av_packet_get_side_data(packet,AV_PKT_DATA_NEW_EXTRADATA,&configSize)) {
            auto config=video;
            config.kind=SampleKind::CodecConfig;
            config.payload=PaddedBytes::copy({configBytes,configSize});
            if (ingress.push(std::move(config),now)!=PushStatus::ConfigStored) return 1;
        }
        video.payload=PaddedBytes::copy({packet->data,size_t(packet->size)});
        av_packet_unref(packet);
        if (recover && received==21) ingress.requireKeyframe();
        const auto status=ingress.push(std::move(video),now);
        if (status==PushStatus::WaitingForIdr) { ++skipped; continue; }
        auto queued=ingress.tryPop(now);
        if (status!=PushStatus::Accepted || !queued) return 1;
        if (queued->resetDecoder) {
            if (!queued->configBefore) return 1;
            flush();
            ++epochs;
        }
        CMSampleBufferRef sample=nullptr;
        if(!samples.video(*queued,now,sample) || !sample)return 1;
        if (CMFormatDescriptionGetMediaSubType(CMSampleBufferGetFormatDescription(sample)) !=
            (hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264)) return 1;
        if(!session){
            VTDecompressionOutputCallbackRecord callback{decoded,&count};
            if(VTDecompressionSessionCreate(nullptr,CMSampleBufferGetFormatDescription(sample),nullptr,nullptr,&callback,&session)!=noErr)return 1;
        }
        if(VTDecompressionSessionDecodeFrame(session,sample,0,nullptr,nullptr)!=noErr)return 1;
        CFRelease(sample); ++sent;
    }
    if(!session)return 1;
    flush();
    av_bsf_free(&filter);
    avformat_close_input(&input);av_packet_free(&packet);
    PcmBlock b;b.generation=1;b.rate=48000;b.channels=2;b.samples.resize(960*2);
    CMSampleBufferRef audio=nullptr;
    if(!samples.audio(b,72000000000LL,audio))return 1;
    bool pcm=CMSampleBufferGetNumSamples(audio)==960 &&
             CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(audio),CMTimeMake(7200,1))==0;
    CFRelease(audio);
    printf("Submitted %d %s frames, decoded %d, errors %d, PCM at 2h %s\n",
           sent,hevc?"H.265":"H.264",count.pictures.load(),count.errors.load(),pcm?"ok":"failed");
    printf("Ingress received %d, dropped %d, decoder epochs %d\n",received,skipped,epochs);
    return !(sent>0&&sent==count.pictures&&count.errors==0&&pcm&&
        (recover ? (skipped>0 && epochs>=2) : skipped==0));
}
