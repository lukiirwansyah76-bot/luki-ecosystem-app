# LDV Movie Android APK

This repository builds the Android application with Capacitor 7.

## Build

The GitHub Actions workflow `.github/workflows/build-ldv-movie-android.yml` runs on changes under `ldv-movie/` and can also be started manually from the Actions tab.

The workflow:
1. Installs the Capacitor dependencies from the repository root.
2. Generates the native Android project with `npx cap add android`.
3. Copies the `ldv-movie/` web application into the Android project with `npx cap sync android`.
4. Builds a debug APK with Gradle.
5. Uploads `app-debug.apk` as the `LDV-Movie-Android-APK` artifact.

The debug APK is for direct testing on Android. A release APK/AAB for public distribution requires a separately managed signing key.
