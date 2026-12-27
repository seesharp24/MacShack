// clang -std=c11 -Wall -Wextra -Werror host/probe/test_air_audio.c -o /tmp/air_audio && /tmp/air_audio
#include "../../shims/AudioToolbox/ShackAIRAudio.h"
#include <assert.h>
#include <stdio.h>

typedef struct {
    int16_t value;
    AudioUnitRenderActionFlags flags;
    OSStatus status;
    int calls;
} Input;

static OSStatus render(void *ref, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts,
                       UInt32 bus, UInt32 frames, AudioBufferList *io) {
    Input *in = ref;
    assert(!ts && !bus && frames == 2);
    in->calls++;
    if (flags) *flags |= in->flags;
    if (in->value) ((int16_t *)io->mBuffers[0].mData)[3] = in->value;
    return in->status;
}

int main(void) {
    AudioStreamBasicDescription f = {.mFormatID=kAudioFormatLinearPCM, .mSampleRate=44100,
        .mFormatFlags=kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
        .mBitsPerChannel=16, .mBytesPerFrame=4, .mChannelsPerFrame=2};
    assert(ShackAIRS16Stereo(&f));
    f.mFormatFlags |= kAudioFormatFlagIsNonInterleaved;
    assert(!ShackAIRS16Stereo(&f));
    f.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked;
    assert(!ShackAIRS16Stereo(&f));
    assert(!ShackAIRS16Stereo(NULL));

    const AudioUnitRenderActionFlags silent = kAudioUnitRenderAction_OutputIsSilence;
    const AudioUnitRenderActionFlags other = kAudioUnitRenderAction_PreRender;
    AudioUnitRenderActionFlags flags = other;
    int16_t data[] = {11,12,13,14,15};
    AudioBufferList io = {.mNumberBuffers=1, .mBuffers={{2,8,data}}};
    Input in = {.value=INT16_MIN, .flags=silent};
    float peak;
    bool corrected;
    #define RUN() ShackAIRRender(render, &in, &flags, NULL, 0, 2, &io, &peak, &corrected)
    assert(!RUN() && corrected && flags == other && peak == 1.0f);
    assert(!data[0] && !data[1] && !data[2] && data[3] == INT16_MIN && data[4] == 15);
    in.value = 0;
    assert(!RUN() && !corrected && flags == (other | silent) && peak == 0 && data[3] == 0);
    in.value = 1024;
    in.status = -50;
    assert(RUN() == -50 && !corrected && (flags & silent));
    in.status = 0;
    in.flags = silent | kAudioUnitRenderAction_PostRenderError;
    assert(!RUN() && !corrected && (flags & silent));
    flags = other;
    in.flags = 0;
    assert(!RUN() && !corrected && flags == other && peak == 0.03125f);
    in.value = 0;
    io.mBuffers[0].mDataByteSize = 4;
    assert(!RUN() && !corrected && data[3] == 1024);
    io.mBuffers[0].mData = NULL;
    assert(!RUN() && !corrected);
    assert(in.calls == 7);
    puts("AIR stereo output, silence, partial writes, errors and format checks passed");
}
