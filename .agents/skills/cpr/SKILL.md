---
name: cpr
description: "Triggers the clog changelog workflow, runs automated widget and unit tests, and compiles + deploys the production release to Firebase Hosting after a successful commit and push."
---

# cpr Skill (Commit, Push, Release)

This skill automates the entire verification, changelog generation, commit, push, and deployment release process.

## Workflow

1. **Invoke clog**:
   - Perform the `clog` skill steps to extract today's git changes, format them as entries with instructions, append them to `defaultLogs` in `lib/views/main_view.dart`, and reset the changelog notification badge seen status.

2. **Automated Verification & Testing**:
   - Run `flutter test` to ensure all 12+ unit and widget tests (including adding/deleting tests) compile and pass successfully.
   - Run `flutter analyze` to verify that there are no static analyzer warnings or compilation issues.

3. **Commit & Push (Requires User Confirmation)**:
   - Ask the user for explicit confirmation before committing and pushing (e.g., "Do you want me to commit and push these changes now?").
   - Once confirmed, stage all modifications (`git add .`).
   - Commit the changes with a meaningful message prefixed with an appropriate git emoji (e.g. `git commit -m "✨ feat: add new toaster notification"`, `git commit -m "🐛 fix: resolve layout overflow"`, `git commit -m "🎨 style: change roster delete icons"`, `git commit -m "📝 docs: update walkthrough"`).
   - Push to the main branch (`git push origin main`).

4. **Production Build & Release (Requires User Confirmation)**:
   - Ask the user for explicit confirmation before building and releasing (e.g., "Do you want to deploy the release now?").
   - Once confirmed, build the production web bundle (`flutter build web`).
   - Deploy the compiled artifacts to Firebase Hosting using `npx -y firebase-tools@latest deploy --only hosting`.
   - Provide the user with the final live deployment link.
