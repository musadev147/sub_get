# Course video admin setup

The admin screen uses Firebase Authentication, Cloud Firestore, and Cloud Storage.

## Admin account

The app recognizes `admin@admin.com` as its legacy admin email, but this repository does not contain a Firebase Auth password or prove that the account exists. Create or reset the password in Firebase Console under **Authentication → Users**. Do not put the password in the app or source control.

For course uploads, the signed-in admin must also have the Firebase custom claim `admin: true`. Set that claim from a trusted Admin SDK environment for the intended user's UID; never add a client-side action that grants this claim.

## Rules

Deploy [storage.rules](storage.rules) to the same Firebase project used by the Android app. Merge this Firestore rule into the project's existing Firestore rules so everyone can read published courses while only admins can write them:

```text
match /course_videos/{videoId} {
  allow read: if true;
  allow create, update, delete: if request.auth != null
                                && request.auth.token.admin == true;
}
```

Do not replace the project's full Firestore rules with this snippet; preserve the rules for the other app collections.
