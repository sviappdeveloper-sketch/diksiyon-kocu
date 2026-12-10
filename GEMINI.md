# GEMINI.md

Read and follow AGENTS.md and docs/ARCHITECTURE.md before any change.

Tasks come from GitHub issues labelled `gemini-task`. When the user types `/gorev <number>`, follow `.agents/workflows/gorev.md`: read the issue, branch `gemini/<number>-<short-name>` from an up-to-date `main`, implement, verify (`flutter analyze`, `flutter test`, `flutter build apk --debug`), push and open a pull request. Never merge; the architect reviews and merges.
