# AGENTS.md — Diksiyon Koçu

You are the implementer. The architect is Claude; the plan lives in docs/ARCHITECTURE.md.
Read docs/ARCHITECTURE.md and this file before every task.

## What this app is
A Flutter Android app that coaches the user in Turkish diction and news-anchor presentation. It records the user's voice, gets scored feedback from Gemini through Firebase AI Logic, measures their level, builds a training plan, corrects their expressions and offers a teleprompter studio.

## Stack and layout
Flutter + Riverpod + go_router + Firebase (Auth, Firestore, App Check, AI Logic). Package id `com.sviapp.diksiyonkocu`. Folder layout, data model and AI schemas are in docs/ARCHITECTURE.md sections 3–7.

## Hard rules
- Do exactly the task in the issue. No unrelated refactors, renames or "improvements".
- Never delete or disable an existing feature unless the issue says so.
- Never touch signing keys, keystores, google-services.json, GoogleService-Info.plist, firestore.rules, CI secrets or .github/workflows unless the issue explicitly asks.
- Never commit secrets, passwords or API keys. Firebase AI Logic needs no API key in code.
- Do not change another app's Firebase project, bundle id or package name. This app uses only the `diksiyon-kocu` Firebase project.
- Developer name is always "Svi App Developer"; site sviapp.com; contact iletisim@sviapp.com.
- User-facing text is Turkish (with correct Turkish characters ç ğ ı İ ö ş ü â) unless the issue says otherwise.
- `assets/content/curriculum.json` and `assets/prompts/*.md` are written by the architect. Load them; do not rewrite, translate or shorten them. If you find an error, mention it in the PR description.
- All Gemini calls go through `lib/core/ai/ai_service.dart`; the model name exists only in `AiConfig.model`.
- Never upload or store user audio anywhere except the device.
- Keep changes small. One issue = one branch = one pull request.
- If the task is unclear or conflicts with ARCHITECTURE.md, stop and write the question in the PR description instead of guessing.

## How to verify
- `flutter pub get`
- `flutter analyze` → no errors or warnings
- `flutter test` → all pass (add unit tests for model parsing and pure logic you add)
- `flutter build apk --debug` succeeds
- If an emulator/device is available, run the app and check the screens touched by the issue.

## Pull request format
- Title: `<issue #>: <short summary>`
- Body: what changed, files touched, how you tested, anything left undone.
