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

Full Xcode is required, not just the Command Line Tools (SwiftUI macros are missing from the CLT). If `xcode-select -p` points at `/Library/Developer/CommandLineTools`, prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Two modes: **Transcription** (default preset `level`) and **Listening** (default preset `denoise`). The app opens in Listening; all presets stay selectable under **Advanced**. Measured results and caveats are in `docs/RECOMMENDATION.md`: on one real recording, `level` matched `raw` for transcription, and spectral denoise scored about 2 points worse for a recognizer but was clearest by ear.

Presets: `raw`, `hpf`, `level`, `denoise` (mild, tuned for ASR; the app default), and `listening` (stronger denoise, 14 dB max attenuation, for human listening). Output is always 16 kHz mono for now; exporting at the source rate is not implemented. Note `swift test` builds in debug, which is far slower than release for the denoiser; use `-c release -Xswiftc -enable-testing` when timing.

Input formats: m4a (AAC or Apple Lossless, any extension case, e.g. Just Press Record's `.M4A`), wav, mp3, caf. Decoding is by content, not extension, and is covered by `M4ATests`.

```sh
swift build -c release
swift test
swift run -c release SoundScrubApp
```

## Package as a Mac app

```bash
scripts/package-app.sh            # builds dist/SoundScrub.app (git-ignored)
scripts/package-app.sh --install  # also copies it to ~/Applications
```

The script uses full Xcode automatically if `xcode-select` points at the Command Line Tools. The app is ad-hoc
signed, not notarized. An app you build yourself opens normally. If you copy it to another Mac and macOS
blocks it, right-click the app, choose **Open**, then confirm (or allow it under System Settings, Privacy & Security).
The app icon is `resources/AppIcon.icns`, generated from `resources/AppIcon-source.svg` by `scripts/make-icon.sh`.

The window is a light "Studio" layout: a sidebar of recordings opened this session, the file's real waveform (Original, or Cleaned after an export), Transcription/Listening modes, cleanup-strength chips, and an export bar. You can also open files with Finder's Open With, or `open -a dist/SoundScrub.app file.m4a`. The Cleaned waveform clears if you change the preset, since it no longer matches.

While a file is processing the app shows a progress bar with a percentage (decode, cleanup, then save) and a
**Cancel** button. Cancelling leaves no partial output file.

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
