#pragma once
#include <AudioToolbox/AudioToolbox.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

static inline bool ShackAIRS16Stereo(const AudioStreamBasicDescription *f) {
    return f && f->mFormatID == kAudioFormatLinearPCM &&
           f->mFormatFlags == (kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked) &&
           f->mChannelsPerFrame == 2 && f->mBitsPerChannel == 16 && f->mBytesPerFrame == 4;
}

// AIR can mark a populated buffer as silent. RemoteIO may then skip it entirely.
// Clear the requested output before the guest runs so that an unwritten or
// partially filled buffer cannot replay stale samples. Never change guest PCM.
static inline OSStatus ShackAIRRender(AURenderCallback proc, void *ref, AudioUnitRenderActionFlags *flags,
                                      const AudioTimeStamp *ts, UInt32 bus, UInt32 frames, AudioBufferList *io,
                                      float *peak, bool *corrected) {
    *peak = 0;
    *corrected = false;
    if (bus || !frames || !io || io->mNumberBuffers != 1 || io->mBuffers[0].mNumberChannels != 2 ||
        !io->mBuffers[0].mData || frames > io->mBuffers[0].mDataByteSize / 4)
        return proc(ref, flags, ts, bus, frames, io);
    unsigned char *samples = io->mBuffers[0].mData;
    UInt32 bytes = frames * 4;
    memset(samples, 0, bytes);
    OSStatus status = proc(ref, flags, ts, bus, frames, io);
    if (status || io->mNumberBuffers != 1 || io->mBuffers[0].mNumberChannels != 2 ||
        io->mBuffers[0].mData != samples || io->mBuffers[0].mDataByteSize < bytes)
        return status;
    int max = 0;
    for (UInt32 i = 0; i < bytes; i += 2) {
        int16_t sample;
        memcpy(&sample, samples + i, sizeof sample);
        int amplitude = sample < 0 ? -(int)sample : sample;
        if (amplitude > max) max = amplitude;
    }
    *peak = max / 32768.0f;
    if (max && flags && (*flags & kAudioUnitRenderAction_OutputIsSilence) &&
        !(*flags & kAudioUnitRenderAction_PostRenderError)) {
        *flags &= ~kAudioUnitRenderAction_OutputIsSilence;
        *corrected = true;
    }
    return status;
}
