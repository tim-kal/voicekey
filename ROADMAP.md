# Roadmap

VoiceKey is early. The core dictation loop works, but these are the main gaps before calling it a polished public app.

## Product Gaps

- First-run onboarding for Microphone, Input Monitoring, Accessibility, provider selection, and local model download.
- App icon, version metadata, and a cleaner Settings layout.
- Launch at login.
- In-app controls to delete the OpenAI API key and local history.
- Better visible diagnostics when global shortcuts or Accessibility insertion fail.
- Direct text insertion fallback for apps where paste confirmation is unreliable.
- Retry queue for more than one cached recording.

## Transcription

- Generic provider capability layer:
  - batch transcription
  - rolling chunk transcription
  - true streaming transcription
- Incremental/chunked local transcription to reduce post-release latency.
- Benchmark Parakeet v3, WhisperKit, whisper.cpp, Apple Speech, and Qwen-style local models on real dictation.
- Better German and mixed English/German quality testing.
- Optional local text cleanup/punctuation pass that does not require cloud APIs.

## Local Models

- Pin model revisions and verify downloaded artifacts where possible.
- Add a model deletion control.
- Show model memory/disk impact more clearly.
- Support multiple local model choices without changing protected dictation behavior.

## Security And Release

- Developer ID signing and notarization.
- Gatekeeper validation for release artifacts.
- Privacy policy for public distribution.
- Crash-safe temporary audio cleanup on launch.
- Explicit network timeout and retry policy.
- Automatic retry/backoff for transient OpenAI upload failures.
- Basic automated tests for privacy defaults, history storage, and provider selection.

## Known Limitations

- Local Parakeet v3 currently uses a short batch CoreML model path, not true streaming.
- Direct `Fn` capture depends on macOS settings and hardware behavior.
- The app requires powerful macOS permissions by design: Microphone, Input Monitoring, and Accessibility.
- App Store distribution may not be feasible without major UX changes because of global hotkeys and cross-app insertion.
