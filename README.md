# SoundScrub

SoundScrub is a native macOS app (Swift/SwiftUI, macOS 14+) that cleans up iPhone-recorded audio of public talks and lectures (e.g., from Just Press Record) so speech-to-text is more accurate and the AI summaries made from the transcripts are more faithful.

It processes audio locally and measures its results by word error rate (WER).

## Status

Prototype. See [docs/RECOMMENDATION.md](docs/RECOMMENDATION.md) for the enhancement-stack analysis.
**This code has not been compiled or run yet** (it was written in a Linux sandbox without a Swift toolchain). Expect to fix a few compile errors on first build.

## Layout

- `Sources/SoundScrubCore`: decode to 16 kHz mono, cleanup pipeline (high-pass, mild spectral denoise, slow leveler), 16-bit WAV export, WER and word diff. No third-party dependencies.
- `Sources/SoundScrubApp`: minimal SwiftUI app: choose a file, pick a preset, export a 16 kHz mono WAV.
- `Sources/soundscrub-bench`: CLI that cleans a file with each preset, transcribes each result with [WhisperKit](https://github.com/argmaxinc/WhisperKit), and writes a WER table plus word-level diffs.
- `Tests/SoundScrubCoreTests`: WER, FFT, denoiser and pipeline sanity tests.
- `tools/denoiser_reference.py`: numpy port of the denoiser used to sanity-check the algorithm.

Presets, in increasing aggressiveness: `raw` (resample only), `hpf`, `level`, `denoise`.

## Build and run (macOS 14+, Xcode 15.3+ / Swift 5.9+)

```sh
swift build -c release
swift test
swift run -c release SoundScrubApp
```

## Benchmark

Best practice: take a recording and a human-corrected transcript of it, then run

```sh
swift run -c release soundscrub-bench talk.m4a --reference talk.txt --model small.en
```

Results land in `bench-out/`: the cleaned WAV and transcript for each preset, plus `report.md` with a
WER table (substitutions, deletions, insertions) and an inline diff such as `the [quick -> quack] brown [-fox]`.
Without `--reference` the report shows only how much each preset changed the transcript compared with `raw`.
That is **not** accuracy, so don't pick a default from it. The first run downloads the Whisper model.
Options: `--presets raw,level`, `--out DIR`, `--model <WhisperKit model name>`.

## License

MIT
