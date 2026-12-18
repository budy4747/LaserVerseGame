# Hint and Ad System

## Implementation

- `scripts/managers/hint_config.gd` is the single source for starter, daily, rewarded, and world hint grants, inventory cap, and per-level usage limits.
- `scripts/managers/hint_manager.gd` asks the existing puzzle solver for a one-action recommendation. Gameplay rechecks the board state before showing it and charges only after the recommendation is displayed.
- `scripts/managers/reward_manager.gd` handles daily claims and one reward per rewarded-ad session. Reward callbacks are issued by AdMob only after its earned-reward event.
- `scripts/managers/tip_manager.gd` tracks mechanic introductions, idle assistance, and restarts. Smart tips are disabled through the existing Settings toggle.
- `scripts/managers/ad_manager.gd` owns AdMob, consent, banner visibility, retry states, fullscreen exclusion, interstitial cadence, and cooldown.
- `UI/RewardedAdDialog.tscn` and `UI/RewardedAdDialog.gd` provide the centered themed rewarded-hint dialog.

New save fields for interstitial completion count and last-show time are optional, so existing saves remain readable. The fields are written through SaveManager as completion and ad events occur.

## Ad configuration

The project includes the Poing Studios Godot AdMob plugin 5.1.0 and its Android native libraries. Debug builds use Google's official rewarded, interstitial, and banner test unit IDs. Release builds use the production unit IDs in `AdManager`; replace those values with the approved IDs for the publishing AdMob account. Banner production ID is intentionally empty until configured.

UMP consent is requested before SDK initialization. Ad requests stay disabled while consent is unknown or required. Child-directed, under-age, and content-rating request flags can be set through `AdManager.configure_privacy()` to match the app's declared audience and store listing. Recheck the relevant store and advertising requirements before publishing.

## Verification

Regression coverage was added for third-restart assistance, replay exclusion, interstitial count persistence, the five-completion threshold, and cooldown persistence. Existing gameplay regression coverage exercises hint inventory, daily grants, solver suggestions, reward callback duplication, save restoration, and unavailable-ad behavior.

These tests and a fresh Android export could not be run in this session: no Godot CLI was found, the Godot editor MCP connection is unavailable, and no Android device is connected. The workspace contains an earlier APK with stale Android metadata; it predates these source edits and is not evidence that this implementation builds or runs on-device. Run `tests/gameplay_regression.tscn` and export/install a debug Android APK with the test IDs before accepting the Android verification as complete. Test rewarded completion and dismissal without reward, interstitial cooldown and cadence, offline play, consent states, and banner placement on-device.

Before release, confirm Godot 4.8 export templates and Android SDK/JDK settings in the local editor, confirm the AdMob app ID and production unit IDs, confirm audience/consent settings, then export and install a release-signed package. No signing credentials should be committed.
