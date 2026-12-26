# Building IRONLOG

You need [Flutter](https://docs.flutter.dev/get-started/install/linux) 3.50 or
newer on the stable channel.

```bash
git clone https://github.com/abdullah-netiz/ironlog.git
cd ironlog
flutter pub get
dart analyze
flutter test
```

## Linux

```bash
sudo dnf install clang cmake ninja-build pkgconf-pkg-config gtk3-devel   # Fedora
flutter build linux --release
packaging/linux/install.sh          # adds it to your applications menu
```

The program is in `build/linux/x64/release/bundle/`. The `ironlog` file needs the
`lib` and `data` folders beside it.

To make the archive and the AppImage in `dist/`, get
[appimagetool](https://github.com/AppImage/appimagetool/releases) and run:

```bash
APPIMAGETOOL=/path/to/appimagetool-x86_64.AppImage packaging/linux/build_packages.sh
```

## Android

You need JDK 17 or newer and the Android SDK with platforms 36 and 37,
build-tools 36 and NDK 28.2.

```bash
packaging/make_keystore.sh          # once only
flutter build apk --release
```

The result is `build/app/outputs/flutter-apk/app-release.apk`.

> [!WARNING]
> Back up `android/ironlog-release.jks` and `android/key.properties`. Android
> accepts an update only when it is signed with the same key. Both files are
> ignored by git; never publish them.

## Sync with your own Firebase project

Without this step the app builds and works, but does not offer sync.

1. Create a project in the [Firebase console](https://console.firebase.google.com).
   The free plan is enough.
2. Under **Authentication**, turn on **Email/Password**.
3. Create a **Realtime Database** and publish the rules in
   [database.rules.json](../database.rules.json).
4. Under **Project settings**, add a **Web app**. Copy `firebase.example.json` to
   `firebase.json` and fill in its `apiKey` and `databaseURL`.
5. Add this to every build and run command:

```bash
flutter build linux --release --dart-define-from-file=firebase.json
flutter build apk --release --dart-define-from-file=firebase.json
```

To check the project, this creates a temporary account, syncs two devices through
it and deletes it again:

```bash
flutter test --dart-define-from-file=firebase.json tool/live_sync_test.dart
```

### How it works

- Database triggers note every changed record in `sync_log`. Sync fetches what is
  new, merges, then sends what is waiting.
- The newest version of a record wins. A day's water total is one record.
- Argon2id turns the password into three secrets: one to sign in, one to encrypt
  records (AES-256-GCM), and one to hide their names. Only the first is sent.
- The app uses plain HTTPS, because Google's Flutter plugins do not support Linux.

## Project layout

```
lib/core/          constants, theme, database and migrations, calculations, files
lib/models/        plain data types
lib/repositories/  SQL, one class per kind of record
lib/sync/          Firebase connection, encryption, merging
lib/providers/     Riverpod state; every write goes through AppActions
lib/features/      one folder per screen
lib/shared/        widgets used by more than one screen
packaging/         icons, signing key script, Linux launcher and packages
test/              calculations, database, navigation, records and sync tests
integration_test/  starts the real Linux app twice and checks that records survive
tool/              renders every screen to PNG; checks a real Firebase project
```

To change the database, add a step to `lib/core/database/migrations.dart`. Never
edit an old step: installed copies have already run it.

## Releasing

Raise `version:` in `pubspec.yaml`, for example `1.1.1+3` to `1.2.0+4`, and the
version in `lib/core/constants/defaults.dart`. The number after `+` must go up,
or Android refuses the update.
