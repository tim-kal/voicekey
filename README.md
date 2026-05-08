# VoiceKey

VoiceKey is an experimental macOS menu-bar dictation app. Hold a global shortcut, speak, release, and VoiceKey transcribes the recording and inserts the text into the focused app.

It is built as a native Swift/AppKit utility with privacy-conscious defaults:

- global push-to-talk dictation
- `Fn`, `Fn + Space`, and `Option + Space` shortcut modes
- OpenAI transcription with a bring-your-own API key
- optional local Parakeet v3 transcription test mode
- focused-app paste insertion with clipboard restoration on confirmed insert
- non-blocking failure overlay with retry of the latest cached recording
- local usage and cost estimates
- transcript text history disabled by default

VoiceKey does not include an API key. If you use the OpenAI provider, save your own key in Settings; it is stored in macOS Keychain.

## Status

This project is usable but early. It is suitable for developers who are comfortable building from source and granting macOS Accessibility/Input Monitoring permissions to a local utility.

The downloadable app bundle from GitHub releases is intended as a convenience build. Until Developer ID signing and notarization are added, macOS Gatekeeper may require extra confirmation or a local source build.

## Requirements

- macOS 15 or newer
- Apple Silicon Mac recommended for local models
- Xcode command line tools / Swift 5.10+
- Microphone permission
- Input Monitoring permission for global hotkeys
- Accessibility permission for cross-app insertion

## Build

```bash
swift build -c release
./scripts/build_app.sh
```

The app bundle is written to:

```text
.build/app/VoiceKey.app
```

To launch it:

```bash
open .build/app/VoiceKey.app
```

To install and launch from `/Applications`:

```bash
./scripts/install_app.sh
```

By default, `build_app.sh` uses ad-hoc signing so public builds do not embed a local developer certificate. For local development where you want macOS permissions to survive rebuilds, set an explicit identity:

```bash
VOICEKEY_CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./scripts/install_app.sh
```

or allow the script to use the first local Apple Development identity:

```bash
VOICEKEY_USE_LOCAL_DEVELOPMENT_SIGNING=1 ./scripts/install_app.sh
```

## Package

Create a ZIP artifact:

```bash
./scripts/package_release.sh
```

The ZIP is written to `dist/`.

## Setup

On first run, macOS will ask for microphone permission. For automatic insertion, grant:

```text
System Settings -> Privacy & Security -> Accessibility
System Settings -> Privacy & Security -> Input Monitoring
```

If global shortcuts do not work, restart VoiceKey after granting permissions.

## Usage

- Open `VK -> Settings...` and choose `OpenAI` or `Local Parakeet v3 (test)`.
- Choose `Option + Space`, `Fn key`, or `Both`.
- Hold `Fn` or `Option + Space` to record; release to transcribe and insert.
- Press `Fn + Space` to lock dictation on; press it again to stop and insert.
- The overlay shows recording time, active model, audio size, and transcribing/inserting state.
- If transcription fails, the overlay shows a retry button and fades if ignored.
- Use `VK -> Retry Last Recording` to retry the same audio later with the current provider/model.
- Use `VK -> Clear Last Recording` to delete the cached retry audio.

Direct `Fn` capture depends on macOS Input Monitoring permission and keyboard settings. If holding `Fn` does nothing, set:

```text
System Settings -> Keyboard -> Press Fn key to -> Do Nothing
```

## Providers

### OpenAI

OpenAI mode uploads the temporary `.m4a` recording to OpenAI's transcription endpoint with the selected model. Built-in cost estimates currently cover:

- `gpt-4o-mini-transcribe`: `$0.003/minute`
- `gpt-4o-transcribe`: `$0.006/minute`
- `whisper-1`: `$0.006/minute`

These are local estimates, not billing receipts.

### Local Parakeet v3

The local test provider uses the approved CoreML model:

```text
aufklarer/Parakeet-TDT-v3-CoreML-INT8
```

Use `VK -> Settings... -> Download / Update Parakeet` to download it. Local Parakeet entries are recorded as `$0` because they do not use the OpenAI API.

Current limitation: this Parakeet path is batch-mode and capped to short dictations of about 29 seconds. Work is planned to add a generic incremental transcription layer that can support chunked and true-streaming providers.

Hidden smoke-test command:

```bash
.build/release/VoiceKey --test-parakeet /path/to/audio.aiff
```

## Privacy

- API keys are stored in Keychain.
- Transcript text is not stored by default.
- Usage metadata is stored locally for history/cost estimates.
- The latest recording is cached locally as retry audio until another recording replaces it or you clear it.
- Temporary audio files are deleted after transcription.
- Clipboard contents are temporarily used for insertion and restored when insertion is confirmed.

See [SECURITY.md](SECURITY.md) for details.

## Known Gaps

See [ROADMAP.md](ROADMAP.md) for known limitations and useful next improvements.

## Publishing

See [PUBLISHING.md](PUBLISHING.md) for release and notarization requirements.

## Contributing

Issues and PRs are welcome. Please avoid including API keys, private transcripts, local histories, or recordings in reports.

## License

MIT. See [LICENSE](LICENSE).
