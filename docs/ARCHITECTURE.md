# Diksiyon Koçu — Architecture

Architect: Claude. Implementer: Gemini (Antigravity). Developer: Svi App Developer.

## 1. Goal

A personal Turkish diction and news-anchor coach for Android. The user reads texts aloud or speaks freely; the app records audio, sends it to Gemini (via Firebase AI Logic) and returns scored, word-level feedback on pronunciation, stress, intonation, pace, pauses and clarity. It measures the user's level with a placement test, builds a personalised weekly training plan, corrects the user's Turkish expressions, and trains them to present the news like a professional anchor (teleprompter studio).

All user-facing text is **Turkish**. Standard: İstanbul Türkçesi / TRT diction norms, TDK spelling.

## 2. Stack

| Concern | Choice |
|---|---|
| App | Flutter (latest stable), Dart null-safety, Android first (minSdk 24). iOS later, keep code platform-neutral. |
| Package / app id | `com.sviapp.diksiyonkocu` — app label **Diksiyon Koçu** |
| State | `flutter_riverpod` (no code generation) |
| Navigation | `go_router` with a bottom navigation shell |
| Firebase project | **New, dedicated project** `diksiyon-kocu` (never reuse another app's project) |
| Auth | Firebase Auth + Google Sign-In (`google_sign_in`) |
| Database | Cloud Firestore |
| AI | `firebase_ai` (Firebase AI Logic) using the **Gemini Developer API** backend (`FirebaseAI.googleAI()`), works on the free Spark plan. Model name lives in ONE constant `AiConfig.model` (use the current stable Gemini Flash model). |
| Abuse protection | Firebase App Check (Play Integrity; debug provider in debug builds) |
| Recording | `record` package, **WAV, 16 kHz, mono** (Gemini accepts `audio/wav` inline) |
| Playback | `just_audio` |
| Reference pronunciation | `flutter_tts` with `tr-TR` voice (rate 0.45–0.5) |
| Charts | `fl_chart` |
| Local cache | `shared_preferences` (settings, last plan cache) |
| Permissions | `permission_handler` (microphone) |

No server code, no Cloud Functions in v1.

## 3. Folder layout

```
lib/
  main.dart                 # Firebase init, App Check, ProviderScope, router
  app/router.dart           # go_router + shell (4 tabs)
  app/theme.dart            # Material 3, seed colour deep navy #0B2545, accent #E0A100 (studio feel)
  core/ai/ai_config.dart    # model constant, daily limit
  core/ai/ai_service.dart   # all Gemini calls (evaluate, plan, correct, newsScript, placement)
  core/ai/prompts.dart      # loads assets/prompts/*.md
  core/audio/recorder_service.dart
  core/audio/player_service.dart
  core/audio/tts_service.dart
  core/data/models/*.dart   # plain Dart classes with fromJson/toJson
  core/data/curriculum_repository.dart   # reads assets/content/curriculum.json
  core/data/user_repository.dart         # Firestore access
  features/auth/            # login screen
  features/onboarding/      # welcome + placement test
  features/home/            # "Bugün" tab: today's lesson, streak, level
  features/lessons/         # "Dersler" tab: modules → lessons → exercises
  features/practice/        # record → evaluate → feedback screens (shared by all exercises)
  features/studio/          # "Stüdyo" tab: teleprompter + news-script generator
  features/correct/         # "İfade Düzeltici" (reached from Home and Studio)
  features/progress/        # "İlerleme" tab: charts, history, level
assets/
  content/curriculum.json   # all lesson content (written by the architect — do not rewrite)
  prompts/*.md              # AI prompts (written by the architect — do not rewrite)
```

Bottom tabs: **Bugün**, **Dersler**, **Stüdyo**, **İlerleme**. Profile/settings from an app-bar icon.

## 4. Content model (`assets/content/curriculum.json`)

```
{ version, levels[], modules[], placementTest[] }
level   { id 1..5, name, minScore, description }
module  { id, title, summary, icon (Material icon name), minLevel, lessons[] }
lesson  { id, title, theory (plain text, \n paragraphs), tips[], exercises[] }
exercise{ id, type, instruction, text?, durationSec?, focus[], targetWpm? }
```

Exercise `type`:
- `breath` — timed breathing / sustain exercise. Timer UI only, no AI. Optional "record sustain" just measures seconds of voice.
- `warmup` — articulation warm-up: show instruction, timer, no AI.
- `read` — user reads `text` aloud → record → AI evaluation.
- `repeat` — app speaks `text` with TTS first, user repeats → AI evaluation.
- `free` — user speaks freely on `text` (a topic) for `durationSec` → AI evaluation (no reference text).
- `news` — opens the text in the Studio teleprompter → record → AI evaluation with anchor criteria.

`focus` tags tell the evaluator what to weigh: `telaffuz`, `vurgu`, `tonlama`, `durak`, `hiz`, `netlik`, `akicilik`, `ifade`.

## 5. AI features (all in `AiService`)

All calls use structured JSON output (`responseMimeType: application/json` + `responseSchema`). The prompt text is loaded from `assets/prompts/`. Placeholders in prompts use `{{name}}`.

| Method | Prompt file | Input | Output (JSON) |
|---|---|---|---|
| `evaluate` | `evaluate.md` | WAV bytes, exercise type, reference text (nullable), focus tags, user level | `EvaluationResult` |
| `placement` | `evaluate.md` (per item) then local scoring | 5 recordings | level 1..5 + weakness tags |
| `buildPlan` | `plan.md` | level, weakness tags, last 10 session summaries, curriculum lesson ids | `TrainingPlan` (7 days) |
| `correctExpression` | `correct.md` | user text (typed) or WAV (spoken) | `CorrectionResult` |
| `newsScript` | `news_script.md` | category, length (short/medium/long), level | `NewsScript` |

### EvaluationResult schema
```
{
  transcript: string,               // what the user actually said
  overall: int 0..100,
  scores: { telaffuz, vurgu, tonlama, durak, hiz, netlik, akicilik : int 0..100 },
  wpm: int,                         // estimated words per minute
  issues: [ { word: string, said: string, correct: string, type: string, tip: string } ],
  strengths: [string],              // max 3
  nextSteps: [string],              // max 3, concrete
  summary: string                   // 1–2 sentences, encouraging, Turkish
}
```
UI: big overall score ring, 7 mini score bars, transcript with each `issues[].word` highlighted (tap → bottom sheet with said/correct/tip and a 🔊 button that plays `correct` with TTS), strengths/next steps, buttons **Tekrar dene**, **Kaydımı dinle**, **Devam**.

### TrainingPlan schema
```
{ weekGoal: string, days: [ { day: 1..7, title: string, lessonIds: [string], exerciseIds: [string], minutes: int, note: string } ] }
```
Only ids that exist in `curriculum.json` are allowed; the service must drop unknown ids after parsing.

### CorrectionResult schema
```
{ original: string, corrected: string, changes: [ { from: string, to: string, reason: string } ], anchorVersion: string, note: string }
```
`anchorVersion` = how a news anchor would say the same thing.

### NewsScript schema
```
{ title: string, category: string, spot: string, body: [string], wordCount: int, estimatedSeconds: int, pronunciationNotes: [ { word: string, note: string } ] }
```
News scripts are always **fictional and clearly neutral** (no real politicians, no real tragedies); category list: Gündem (yerel), Ekonomi, Bilim-Teknoloji, Spor, Kültür-Sanat, Hava Durumu, Sağlık (genel).

## 6. Levels

| id | name | overall avg |
|---|---|---|
| 1 | Başlangıç | 0–44 |
| 2 | Gelişen | 45–59 |
| 3 | Orta | 60–71 |
| 4 | İleri | 72–83 |
| 5 | Spiker | 84–100 |

Current level = level of the rolling average `overall` of the last 20 evaluated sessions (placement counts as the first sessions). Level can go up at most one step per day; it is shown with a progress bar to the next level.

## 7. Firestore data model

```
users/{uid}
  displayName, photoUrl, createdAt, level (int), levelScore (double),
  weaknesses: [string], streak: int, lastPracticeDate: 'YYYY-MM-DD' (Europe/Istanbul),
  placementDone: bool, minutesPerDay: int (10|15|20|30, asked in onboarding), dailyAi: { date: 'YYYY-MM-DD', count: int }
users/{uid}/sessions/{autoId}
  createdAt, exerciseId, lessonId, type, overall, scores{...}, wpm, issueWords[string] (max 10), summary
users/{uid}/plans/current
  createdAt, weekGoal, days[...], completed: { 'dayN': true }
```
Audio is **never uploaded or stored in Firestore**; recordings stay on the device (app documents dir, keep last 30, delete older).

Security rules (`firestore.rules`): a user may read/write only `users/{uid}/**` where `uid == request.auth.uid`; field-type validation on writes. Deploying rules is done by the user after Claude asks.

## 8. Cost guard

`AiConfig.dailyLimit = 40` AI calls per user per day (Europe/Istanbul date). Checked and incremented in a Firestore transaction before each call; when reached, show "Bugünlük yapay zekâ hakkın doldu, yarın devam!" and still allow non-AI exercises. Audio longer than 90 s is refused before sending.

## 9. Error handling

- No internet / AI error → friendly Turkish message + **Tekrar dene**; never crash.
- Invalid JSON from the model → retry once, then show error.
- Microphone permission denied → explanation screen with button to open settings.

## 10. Build & release

- `flutter analyze` must be clean; `flutter test` must pass.
- Debug: `flutter run`. Release: `flutter build appbundle` (signing is configured by the user later; never commit keystores).
- Play Store submission and version bumps only after the user approves.

## 11. Decisions log

- 2026-12-10: Flutter chosen (not WebView) for reliable microphone recording and native TTS.
- 2026-12-10: Gemini via Firebase AI Logic chosen over on-device speech recognition because it can judge stress, intonation and pace directly from audio.
- 2026-12-10: Google Sign-In + Firestore so progress survives a phone change. Audio stays on device for privacy and cost.
- 2026-12-10: Lesson content and prompts are written by the architect in `assets/`; the implementer must not rewrite them, only load them.
