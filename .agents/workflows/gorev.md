---
description: Take a GitHub issue (gemini-task) and deliver it as a pull request
---

Usage: `/gorev <issue number>`

1. Read AGENTS.md and docs/ARCHITECTURE.md.
2. Read the issue: `gh issue view <number> --repo sviappdeveloper-sketch/diksiyon-kocu` (if `gh` is not available, open https://github.com/sviappdeveloper-sketch/diksiyon-kocu/issues/<number> in the browser).
3. If the issue says "Depends on #N", check that #N is closed/merged. If not, stop and tell the user in Turkish.
4. `git checkout main && git pull`
5. `git checkout -b gemini/<number>-<short-kebab-name>`
6. Write a short plan, then implement exactly the issue's Steps and Acceptance criteria. Respect the "Do not" list.
7. Verify: `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --debug`. Fix every error you introduced.
8. Commit with message `<number>: <short summary>`, push the branch.
9. Open a pull request to `main`: title `<number>: <short summary>`, body = what changed, files touched, how you tested, anything left undone, and `Closes #<number>`.
10. Never merge the pull request. Tell the user in Turkish: "PR açıldı, diksiyon-kocu #<PR numarası>" so they can tell Claude.
