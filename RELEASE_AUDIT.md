# Release UI and Functionality Audit

Updated: 2026-12-16

## Fixes made

- Enabled Android edge-to-edge rendering and system bars in the Android export preset.
- Added Android and iOS safe-area inset handling for the gameplay header, board, footer, menus, buttons, and level list. Insets are recalculated when the viewport resizes.
- Routed board taps through viewport input and converted positions into the game Control's local coordinates, avoiding dependence on GUI hit testing in exports.
- Prevented Android/iOS board actions from also consuming the synthesized mouse event for the same finger input. This duplicate route could rotate a mirror twice and burn multiple move-limit moves on a single touch. Desktop mouse input remains enabled.
- Kept menu and level-list controls centered within the available safe area and bounded them against the bottom inset.
- Corrected stale responsive regression expectations to compare difficulty metadata against the current progression rules, and added asymmetric safe-area checks plus all-campaign touch-coordinate and mirror move/undo regressions.

## Checks completed

- Godot editor loaded the project with zero errors and zero warnings before the Android deploy attempt.
- Editor runtime interaction checks succeeded for menu navigation, level start, hint solving Level 1, undo, pause/resume, restart, board tap, tutorial, and level selection.
- `python3 tools/validate_levels.py --expect-total 500`: **passed**; all 500 level schemas, mirror configurations, solvability, star bands, and bounded laser traces validated.
- Existing responsive regression output recorded 65 checks with 8 failures from stale hard-coded tier labels. The assertions and new campaign-input checks were updated, but the Godot suite could not be rerun after the MCP editor disconnected.
- No actual release APK was produced or installed in this session.

## Release verification blocked

- Android device installation is unavailable: no device is connected, and the sandbox prevents the ADB server from opening its local socket.
- Godot MCP disconnected during the export/deploy attempt. The shell has no Godot executable, so a release export could not be run directly.
- The Android preset has no configured release keystore path or credentials. A production-signed artifact cannot be verified without the project's signing key.
- Device checks for safe areas, status/navigation bars, touch input, and release-only AdMob behavior remain unverified.

The app currently has a single dark visual theme and no theme-switching control or saved theme preference. There was no existing light-theme behavior to repair in this project.
