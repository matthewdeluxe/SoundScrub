# Speech-enhancement stack: recommendation

Target: far-field iPhone recordings of talks and lectures, processed locally on Apple Silicon, judged by
transcription accuracy (WER), not by how the result sounds.

_Provenance: this comes from prior knowledge of these projects, not from live benchmarking or a fresh
check of upstream docs and licenses. The benchmark harness in this repo is how the claims below get
confirmed on real recordings. Re-check licenses before shipping._

## Key point: enhancement often hurts ASR

Whisper-class models are trained on huge amounts of noisy, reverberant audio. Published work on
modern ASR repeatedly finds that neural speech enhancement (trained to sound good) can leave the WER
unchanged or worse, because it introduces artifacts, smears consonants, and hallucinates over low-SNR
speech. The things that reliably help are boring: correct sample-rate/mono conversion, removing
sub-speech rumble, and keeping speech at a sensible level so quiet passages are not lost. So the
recommended design is a **ladder of presets measured against a raw baseline**, not a bet on one model.

## Options

| Option | Quality on far-field talks | Speed (Apple Silicon) | License | Fit |
|---|---|---|---|---|
| Apple Voice Isolation / voice-processing I/O | Good, but only for **live** mic capture. No supported offline file API. | Real time | System feature | Not usable for existing files. |
| High-pass + level control + mild spectral gating (this PR, pure Swift) | Small, safe gain; no learned artifacts | Far faster than real time | MIT (ours) | **Default.** No dependencies, deterministic. |
| RNNoise (also ffmpeg `arnndn`) | Tuned for near-field VoIP at 48 kHz. Modest gain on far-field; can chew quiet consonants. | Very fast (tiny GRU) | BSD-3 | Good first learned-model candidate. Small C library, easy via SwiftPM. |
| DeepFilterNet 3 | Best open full-band denoiser of this class; still trained for perceptual quality, risk of artifacts on reverberant speech | Real-time-capable on CPU; needs ONNX Runtime or a Core ML conversion | MIT / Apache-2.0 | Second candidate, if the benchmark shows denoising helps at all. Integration is the cost. |
| Demucs (htdemucs) | Music source separation; vocals stem is not built for room noise or reverb | Slow (heavy; MPS/Core ML conversion needed) | MIT | Not recommended. |
| ffmpeg filters (`afftdn`, `arnndn`, `highpass`, `loudnorm`) | Fine for experiments | Fast | LGPL/GPL depending on build | Use from the CLI to prototype recipes. Do not bundle if we want to stay MIT-clean. |

Apple Silicon: Swift/Accelerate code and RNNoise run natively. DeepFilterNet and Demucs need an
inference runtime (ONNX Runtime CoreML EP or a Core ML conversion) and add real packaging work.

## Recommendation

1. **Ship the preset ladder now** (`raw`, `hpf`, `level`, `denoise`). It is dependency-free and cheap to
   evaluate. `level` is the provisional default: high-pass plus slow, capped leveling is the least
   likely thing to hurt.
2. **Run the benchmark on 3 to 5 real recordings with human-corrected reference transcripts.** Pick the
   default from measured WER. If `denoise` does not beat `level`, drop it and say so.
3. **Only then** add RNNoise as one more preset (BSD-3, tiny). Add DeepFilterNet only if RNNoise shows
   that learned denoising helps on this audio; otherwise the integration cost is not justified.
4. Longer term, the biggest wins for far-field lecture audio are probably not denoising: better Whisper
   model size, chunking with VAD, and prompting with domain vocabulary. Make the benchmark measure those too.

## What the prototype's denoiser does

512-point STFT (sqrt-Hann, 50 % overlap), per-bin minimum-statistics noise floor over about 3 s,
Wiener-style gain clamped to at most 9 dB attenuation and smoothed over time. The attenuation cap is
the artifact control. A numpy port (`tools/denoiser_reference.py`) confirms exact reconstruction when
the gain is 1 and about +2 dB SNR on synthetic speech-like signal in white noise. That says the algorithm
behaves as designed; it says nothing about WER on real recordings.
