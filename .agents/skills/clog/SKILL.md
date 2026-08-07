---
name: clog
description: "Collects today's git changes, formats them with instructions, appends them to the changelog in lib/views/main_view.dart, and resets the notification badge."
---

# clog Skill

This skill is invoked to summarize the changes made today, formulate clear usage instructions, append them to the changelog database in `lib/views/main_view.dart`, and reset the changelog notification seen status to notify the user.

## Workflow

1. **Retrieve Today's Changes**:
   - Run `git log --since="midnight" --oneline` to see the commits made today.
   - Run `git diff HEAD~1` or look at git history to understand the modifications.

2. **Formulate Changelog Entries**:
   - Create entry titles describing the features.
   - For each change, write a `description` containing:
     - A concise explanation of the change.
     - An explicit `[INSTRUCTIONS]:` section describing how to use or interact with the new behavior.

3. **Save to Firestore**:
   - Run the helper script to append the entry directly to Firestore:
     ```bash
     dart bin/add_changelog.dart "<date>" "<title>" "<description>"
     ```

4. **Verify and Deploy**:
   - Run `flutter analyze` and `flutter test` to ensure there are no compilation or logic errors.
   - Hot restart the local server so the logs are synced.
