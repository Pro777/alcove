# Alcove for iOS

## Product promise

Alcove for iOS is a free, native search client for Alcove instances. It returns
source excerpts from the selected corpus. It does not generate answers, create
an account, collect analytics, or store documents in a hosted service.

The public Congress Alcove instance is the default first-run connection so a
new user can search immediately. Users can replace it with any reachable Alcove
instance they operate or trust.

## Version 1 scope

### Included

- iPhone and iPad SwiftUI app targeting iOS 17 or newer.
- Preconfigured `https://congress.alcove.software` demo.
- Custom `http://` or `https://` Alcove instance connection.
- Health check and visible connection status.
- Semantic, keyword, and hybrid search controls.
- Native result list and result detail with selectable excerpts, metadata, and
  links to source URLs when the server provides them.
- Compatibility with both the current `alcove-default` response from
  `POST /api/search` and the older raw Chroma-shaped response from
  `POST /query` used by the Congress demo.
- No third-party runtime dependencies, account, telemetry, advertising, or
  in-app purchases.

### Deferred

- Ingest and file upload. Mobile ingest needs a deliberate background-transfer,
  document-picker, and server-auth design.
- Bundling the Python Alcove runtime on device. Version 1 is a client for a
  reachable Alcove instance, not a second retrieval engine.
- Authentication. Core Alcove does not ship HTTP auth; a future client can add
  Keychain-backed bearer or reverse-proxy credentials after the server contract
  exists.
- Bonjour discovery, offline result caching, browse mode, saved searches,
  widgets, and share extensions.
- App Store screenshots, signing identity, legal URLs, and review submission
  metadata. The repository includes an initial icon derived from Alcove's lock
  mark; it still needs owner review before submission.

## Architecture

The app is intentionally thin:

```text
SwiftUI views -> AppModel -> AlcoveClient -> selected Alcove HTTP API
```

`AlcoveClient` first posts to the current normalized `/api/search` endpoint.
When the endpoint is absent or method-incompatible, it falls back to the legacy
`/query` endpoint and normalizes that response locally. Search content is kept
in memory. The selected instance URL is the only persisted user setting.

Local-network HTTP is allowed for operator-run Alcove instances; arbitrary
public cleartext traffic is not. Operators should keep Alcove on a trusted LAN
or put TLS and authentication in front of any internet-reachable deployment.

## Build and test

The checked-in Xcode project is generated from `ios/project.yml` with XcodeGen.
XcodeGen is only needed when the project definition changes.

```zsh
cd ios
xcodegen generate
xcodebuild -project Alcove.xcodeproj -scheme Alcove \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Open `ios/Alcove.xcodeproj` for normal development.

## App Store release gate

Before the first free App Store release:

1. Approve the 1024 px lock-mark app icon and add reviewed screenshots.
2. Confirm the bundle identifier, Apple Developer team, signing, and version.
3. Publish support and privacy-policy URLs. The privacy disclosure should state
   that the app collects no data and sends searches only to the server selected
   by the user.
4. Exercise the Congress demo and a local current-version Alcove instance on
   physical iPhone and iPad hardware.
5. Verify Dynamic Type, VoiceOver, dark mode, reduced motion, offline/error
   states, and local-network permission behavior.
6. Archive with the release Xcode version, run App Store validation, and keep
   the final archive and review receipts.
