# Publishing `tinyasr_flutter`

These steps are for the package author (`vahid75hj`).

## 1. Land the plugin on `main`

Open and merge the pull request that adds the Flutter FFI plugin, example, and GitHub Actions workflows.

## 2. Tag `v0.1.0` so native binaries are built

From a clean `main`:

```bash
git checkout main
git pull origin main
git tag v0.1.0
git push origin v0.1.0
```

Pushing the tag starts `.github/workflows/build-native.yml`:

- `ubuntu-latest` builds Android `libtinyasr.so` for `aarch64-linux-android`, `armv7-linux-androideabi`, and `x86_64-linux-android`
- `macos-latest` builds iOS static libraries for `aarch64-apple-ios`, `aarch64-apple-ios-sim`, and `x86_64-apple-ios`, then packs `TinyASR.xcframework`
- the release job uploads:
  - `libtinyasr-arm64-v8a.so`
  - `libtinyasr-armeabi-v7a.so`
  - `libtinyasr-x86_64.so`
  - `TinyASR.xcframework.zip`
  - `SHA256SUMS`

Wait until that workflow is green and the GitHub Release `v0.1.0` lists those assets. The Android Gradle download and iOS `prepare_command` both require this release.

You can also start the same workflow manually with **workflow_dispatch** (artifacts only; a GitHub Release is created only for `v*` tags).

## 3. Test on a real device

```bash
cd example
flutter pub get
flutter run -d <android-device-id>
flutter run -d <ios-device-id>
```

Confirm:

1. Persian and English model download with a progress bar
2. Microphone recording shows live partial text
3. Stop produces a final punctuated transcript and elapsed time
4. A 16 kHz mono WAV file transcribes offline

If a device build cannot download the release yet, build locally:

```bash
scripts/build_native.sh android   # Linux or macOS with NDK
scripts/build_native.sh ios       # macOS only
```

Then set `TINYASR_NATIVE_DIR` / `TINYASR_XCFRAMEWORK` as described in the README.

## 4. Dry-run the pub.dev publish

From the package root:

```bash
dart pub publish --dry-run
# or
flutter pub publish --dry-run
```

Fix any reported errors (missing files, SDK constraints, README, LICENSE, CHANGELOG). Warnings about GPL-3.0 are expected: pub.dev allows GPL packages, and this plugin matches upstream TinyASR.

The published archive must stay under pub.dev's 100 MB limit. Do **not** add `.tzf` models or prebuilt `.so` / `.xcframework` files to the package; apps download models from Hugging Face and native libraries from GitHub Releases.

## 5. Publish

```bash
dart pub publish
```

Confirm the package page shows version `0.1.0`, the README, and the GPL-3.0 license.

## Later versions

1. Bump `version` in `pubspec.yaml`, `CHANGELOG.md`, `android/build.gradle` (`tinyasrVersion`), and `ios/tinyasr_flutter.podspec`.
2. Tag `vX.Y.Z` and wait for native assets.
3. `dart pub publish --dry-run` then `dart pub publish`.
