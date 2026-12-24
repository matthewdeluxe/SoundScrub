# SoundScrub

**Clean up recordings of talks and lectures so they're easier to listen to, and easier for speech-to-text to get right.**

Product page: [apps.mjsparadigm.com/soundscrub](https://apps.mjsparadigm.com/soundscrub/)

SoundScrub is a native macOS app (Swift/SwiftUI, macOS 14+) for audio recorded on a phone from the back of a room: far-field mic, room reverb, HVAC and crowd noise, uneven levels. Drop in a file, pick a mode, and export a cleaned 16 kHz mono WAV. Everything runs locally and offline. Nothing leaves your Mac.

SoundScrub only enhances audio. It does not transcribe. (A development-only benchmark tool uses Whisper to measure whether the cleanup actually helps; see [Benchmark](#benchmark).)

![SoundScrub Studio view: a recording loaded with its original waveform, mode picker and cleanup-strength presets](docs/screenshots/studio.png)

## Features

- **Two modes.** *Transcription* (default preset `level`) is tuned for recognizers. *Listening* (default preset `denoise`) is tuned for human ears.
- **Preset ladder** from least to most processing: `raw` (resample only), `hpf` (high-pass), `level` (high-pass + slow leveler), `denoise` (+ mild spectral denoise), `listening` (stronger denoise, 14 dB max attenuation). All stay selectable under **Advanced**.
- **Real waveform with Original / Cleaned toggle**, a sidebar of recordings opened this session, progress bar and Cancel (cancelling leaves no partial file).
- **Input:** m4a (AAC or Apple Lossless, e.g. Just Press Record's `.M4A`), wav, mp3, caf. Decoded by content, not extension. Also works from Finder's **Open With**.
- **Output:** 16 kHz mono 16-bit WAV.
- **Dependency-free core.** `SoundScrubCore` is pure Swift, deterministic and fast.

## Screenshots

| Processing | Cleaned result |
| --- | --- |
| ![Progress bar with Cancel while a recording is being cleaned](docs/screenshots/processing.png) | ![Cleaned waveform with the Original / Cleaned toggle after export](docs/screenshots/cleaned.png) |

## Design principle: measure, don't guess

Modern speech recognizers are trained on noisy audio, and aggressive enhancement can *raise* word error rate by creating artifacts. So the default for transcription is deliberately gentle, and each preset is evaluated against the raw audio.

On the one real recording measured so far (against a pseudo-reference transcript), `level` matched `raw` (about 5% WER) and `denoise`/`listening` scored about 2 points worse for a recognizer, though they were clearest by ear. That is why Transcription defaults to `level` and the stronger presets are labelled for listening. Details and caveats are in [docs/RECOMMENDATION.md](docs/RECOMMENDATION.md), which also compares RNNoise, DeepFilterNet, Demucs and ffmpeg filters.

## Install

Download `SoundScrub-<version>.zip` from the [Releases](../../releases) page and unzip it. The app is ad-hoc signed, **not notarized**, so on first launch macOS may block it: right-click the app, choose **Open**, then confirm (or allow it under System Settings, Privacy & Security).

Or build it yourself (below). An app you build yourself opens normally.

## Build and run

Requires macOS 14+ and full Xcode 15.3+ (Swift 5.9+). The Command Line Tools alone are not enough because SwiftUI macros are missing from them. If `xcode-select -p` points at `/Library/Developer/CommandLineTools`, prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

```sh
swift build -c release
swift test
swift run -c release SoundScrubApp
```

Package a double-clickable app:

```sh
scripts/package-app.sh            # builds dist/SoundScrub.app (git-ignored)
scripts/package-app.sh --install  # also copies it to ~/Applications
scripts/package-app.sh --zip      # also writes dist/SoundScrub-<version>.zip
```

`swift test` builds in debug, where the denoiser is far slower; use `-c release -Xswiftc -enable-testing` when timing.

## Repository layout

| Path | Contents |
|---|---|
| `Sources/SoundScrubCore` | Decode to 16 kHz mono, cleanup pipeline, WAV export, WER and word diff. No third-party dependencies. |
| `Sources/SoundScrubApp` | The SwiftUI "Studio" app. |
| `Sources/soundscrub-bench` | Dev-only CLI that transcribes each preset with [WhisperKit](https://github.com/argmaxinc/WhisperKit) and reports WER. |
| `Tests/SoundScrubCoreTests` | WER, FFT, denoiser, pipeline and m4a decoding tests. |
| `tools/denoiser_reference.py` | numpy port of the denoiser for sanity checks. |
| `resources/`, `scripts/` | App icon (SVG source + `.icns`), icon generator, packaging script. |
| `docs/RECOMMENDATION.md` | Enhancement-stack analysis and measured results. |

## Benchmark

Take a recording and a human-corrected transcript, then:

```sh
swift run -c release soundscrub-bench talk.m4a --reference talk.txt --model small.en
```

Results land in `bench-out/`: the cleaned WAV and transcript per preset, plus `report.md` with a WER table (substitutions, deletions, insertions) and inline diffs such as `the [quick -> quack] brown [-fox]`. Without `--reference` the report only shows how much each preset changed the transcript relative to `raw`, which is **not** accuracy, so don't choose defaults from it. Options: `--presets raw,level`, `--out DIR`, `--model <WhisperKit model>`. The first run downloads the Whisper model.

## Status and roadmap

Version 0.1.0: working app, tested on a real MacBook Pro. Known gaps:

- Audio playback inside the app, and a batch queue for dropping many files.
- Export at the source sample rate (output is always 16 kHz mono).
- RNNoise as an additional learned-denoiser preset, only if the benchmark shows it helps.
- More benchmark data: 3 to 5 recordings with human-corrected references.
- Developer ID signing and notarization.

## License

[MIT](LICENSE)
