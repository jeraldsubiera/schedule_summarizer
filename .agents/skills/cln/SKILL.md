---
name: cln
description: "Firebase clean up: deletes all documents except club and users"
---

# cln Skill

This skill is used to clean up the Firestore database by deleting all documents and collections except for the `clubs` and `users` collections.

## Workflow

1. Execute the following bash command in the terminal to forcefully and recursively delete the known extraneous collections (`schedules`, `changelogs`, and `settings`).
   
   ```bash
   for col in schedules changelogs settings; do npx -y firebase-tools@latest firestore:delete $col -f -r; done
   ```

2. Wait for the command to complete. It will use the Firebase CLI to securely remove all documents within those collections.

3. Notify the user that the Firebase cleanup is complete, and that all documents except for `clubs` and `users` have been removed.
