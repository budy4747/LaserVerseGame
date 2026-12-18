# Environment Report

Captured 2026-12-14 from `/Users/paperbird/Documents/Anil/Puzzal  GM`.

- OS: macOS 27.2.1 (Apple Silicon, arm64).
- Godot: `godot` and `godot4` are not on PATH; no Godot app or export templates were found in the usual application/template locations. The editor preference files exist, but they are not an executable.
- Java: Android Studio bundles a JDK at `/Applications/Android Studio.app/Contents/jbr/Contents/Home`; Java 25.0.4.1 runs successfully from that path. `/usr/bin/java` itself reports no system Java runtime.
- Android SDK: installed at `/Users/paperbird/Library/Android/sdk`, with Android platforms 33, 34, 36 and 37.0, Build Tools 36.0.0, NDK 28.2.13676358, and Platform Tools (ADB).
- Android command line tools: `sdkmanager` is not on PATH and no `cmdline-tools` directory was found.
- Device/ADB: no device was listed. ADB is installed, but its server cannot bind its local socket in this restricted session (`Operation not permitted`).
- Existing project: this workspace was empty before implementation.
- Available checks: Python 3 and Android SDK tools. Godot cannot be invoked, and ADB cannot connect to a device from this session.

## To build and run on Android

1. Install Godot 4.x Standard for macOS and its matching export templates.
2. In Godot Android export settings, set Java SDK path to `/Applications/Android Studio.app/Contents/jbr/Contents/Home` and Android SDK path to `/Users/paperbird/Library/Android/sdk`.
3. Add the Android command line tools package using Android Studio SDK Manager if Godot requests `sdkmanager`.
4. Export a debug APK with package ID `com.budy.laserverse`, then connect an Android phone with USB debugging enabled.
5. Install and launch the APK from a machine/session where ADB can access its server and device. No APK was created here because Godot and export templates are absent, and no accessible Android device is connected.
