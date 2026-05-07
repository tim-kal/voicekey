# Publishing Specification

VoiceKey is not ready for public release until the checklist below is complete.

## Release Targets

### Direct Download

Recommended first path. Requirements:

- Apple Developer Program membership.
- Developer ID Application certificate.
- Hardened runtime enabled.
- Notarized and stapled `.app`, `.zip`, `.dmg`, or `.pkg`.
- Privacy policy published with the download.
- Clear onboarding for Microphone, Input Monitoring, and Accessibility permissions.

### Mac App Store

High risk for this product shape. App Store distribution requires App Sandbox, and VoiceKey's core UX depends on global keyboard monitoring, Accessibility automation, and cross-app insertion. Treat App Store support as a separate product/legal review, not a packaging task.

## Pre-Publication Checklist

- [ ] Rename bundle identifier from `local.voicekey.app` to a controlled reverse-DNS identifier.
- [ ] Replace development signing with Developer ID signing.
- [ ] Notarize and staple the release artifact.
- [ ] Verify Gatekeeper with `spctl --assess --type execute --verbose=4`.
- [ ] Add an app icon and versioned release metadata.
- [ ] Add a first-run privacy/onboarding screen.
- [ ] Add a Settings control to delete the API key from Keychain.
- [ ] Add a Settings control to delete local history.
- [ ] Keep transcript history opt-in.
- [ ] Add crash-safe temp audio cleanup on launch.
- [ ] Add an explicit network timeout and retry policy.
- [ ] Add update mechanism or document manual updates.
- [ ] Add automated tests for transcript-history privacy defaults.
- [ ] Add manual QA matrix for Apple built-in keyboard, Magic Keyboard, and common external keyboards.
- [ ] Pin local model revisions and document artifact verification.

## Privacy Policy Requirements

The public privacy policy must state:

- VoiceKey records audio only while dictation is active.
- Audio is sent to OpenAI when using the OpenAI transcription provider.
- Users provide their own OpenAI API key.
- API keys are stored in macOS Keychain.
- Transcript text is not stored locally unless the user opts in.
- Usage metadata is stored locally for cost tracking.
- Clipboard contents are temporarily used for insertion and restored when insertion is confirmed.
- VoiceKey does not operate a backend service.

## Release Commands

Development build:

```bash
./scripts/build_app.sh
```

Direct installation on the local machine:

```bash
./scripts/install_app.sh
```

Developer ID release signing and notarization still need a dedicated release script once the Developer ID certificate and Apple notary credentials are available.

Current GitHub release ZIPs are convenience builds for source users. They are not notarized production builds.
