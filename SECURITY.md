# VoiceKey Security Notes

VoiceKey is a local macOS dictation utility. It records audio only while the configured shortcut is active, transcribes that audio with the selected provider, and inserts the returned text into the focused app.

## Data Stored Locally

- OpenAI API key: stored in macOS Keychain under service `local.voicekey.app`.
- Settings: stored in `UserDefaults`.
- History: stored at `~/Library/Application Support/VoiceKey/history.jsonl`.
- Last retry recording: stored at `~/Library/Application Support/VoiceKey/last-recording.m4a` with metadata in `last-recording.json`.
- Temporary audio: written to the system temp directory during transcription and deleted after the request completes.

History and retry-audio storage are permissioned to the current user only (`0700` app support directory, `0600` files). Transcript text is not stored by default. Users can opt in from Settings. The retry recording can be deleted from the VoiceKey menu.

## Data Sent Over The Network

When using the OpenAI provider, VoiceKey sends the recorded `.m4a` file, the selected transcription model, and the transcription prompt to:

```text
https://api.openai.com/v1/audio/transcriptions
```

When using the local Parakeet test provider, VoiceKey downloads the selected CoreML model from Hugging Face / the package model cache path and runs transcription locally. The local provider does not upload dictation audio to OpenAI.

VoiceKey does not run its own server and does not intentionally send local history, clipboard contents, or API keys anywhere else.

## Sensitive Permissions

VoiceKey needs these macOS permissions:

- Microphone: records speech.
- Input Monitoring: observes the global dictation shortcut.
- Accessibility: simulates paste and checks whether insertion succeeded.

These permissions are powerful. Do not install modified builds from untrusted sources.

## Current Hardening

- API key uses Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
- History file is local-user-only.
- Transcript history is opt-in.
- Existing clipboard is restored after confirmed insertion.
- If insertion cannot be confirmed, the transcript is left on the clipboard as a fallback.
- Temporary audio is removed after transcription.
- The latest recording is cached for retry before transcription begins, so network failures do not lose the audio.
- Dictation failures are shown in the floating overlay instead of a blocking system alert.
- Build script signs with hardened runtime enabled.

## Known Limitations

- If the process is killed during a transcription, a temporary `.m4a` file may remain until the OS clears the temp directory.
- The last retry recording may contain sensitive speech. Clear it from the menu if the recording should not remain on disk.
- Dictation audio and transcript text are processed by OpenAI when the OpenAI provider is selected.
- Local model downloads rely on external model hosting and should use pinned/approved model identifiers for public builds.
- Accessibility confirmation depends on the target app exposing focused text through macOS Accessibility.
- This is not sandboxed yet. Mac App Store distribution would require a separate sandbox review and may not be feasible for this UX.

## Responsible Disclosure

Do not include API keys, local histories, or personal transcripts in bug reports. For security reports, include reproduction steps and relevant code paths without private data.
