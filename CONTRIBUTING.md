# Contributing

Thanks for helping improve VoiceKey.

## Ground Rules

- Do not include API keys, private transcripts, recordings, local histories, or personal data in issues or pull requests.
- Keep the core dictation loop stable: hotkey press/release, recording, transcription, insertion, and clipboard fallback.
- Put experimental providers or model behavior behind explicit settings until tested.
- Prefer small, focused pull requests with clear validation steps.

## Local Development

```bash
swift build -c release
./scripts/build_app.sh
```

For local permission stability while iterating, sign with a local development certificate:

```bash
VOICEKEY_USE_LOCAL_DEVELOPMENT_SIGNING=1 ./scripts/install_app.sh
```

Public artifacts should be Developer ID signed and notarized. Ad-hoc builds are useful for source testing but are not polished distribution artifacts.

## Validation

Before opening a pull request, run:

```bash
swift build -c release
./scripts/build_app.sh
codesign --verify --deep --strict --verbose=2 .build/app/VoiceKey.app
plutil -lint .build/app/VoiceKey.app/Contents/Info.plist
```

If you touch hotkeys, insertion, clipboard behavior, or provider selection, include manual QA notes.
