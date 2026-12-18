# Known Issues

Updated: 2026-12-14

- Latest SaveManager, level lock, and completion-action wiring has not been exercised in a responsive Godot runtime session. Godot MCP runtime calls timed out after project reload; editor errors/warnings remained at zero.
- The standalone MCP `validate_script` returned generic code 43 for `game.gd` and the test runner. It also returned that code for the existing simulator despite earlier successful in-game use; treat this validator result as inconclusive until checked with the Godot parser/runtime.
- `scripts/game.gd` still owns state transitions, gameplay orchestration, and much of the UI/gameplay drawing. Architecture extraction is incomplete.
- `SaveManager` has source-level recovery/write logic, but crash safety and recovery behavior are untested. It currently stores `unlocked_level` as a numeric threshold, which assumes level IDs are sequential across worlds.
- Touch and mouse input routes are implemented, but physical touchscreen behavior on Android and mouse event delivery in the editor are not yet confirmed. Safe-area insets, Android back behavior, and multiple portrait aspect ratios also remain unverified.
- The scrollable level selector currently instantiates every level button at once. It contains 425 entries now; Android memory and scroll performance need device profiling, and a virtualized list may be needed.
- Special object simulation (splitter, filter, portal, obstacle) and multi-receiver completion semantics need focused review and tests.
- No automated regression suite has been executed.
- No Android APK/AAB has been exported; signing, icon/splash wiring, and device validation remain open.
- Performance has not been profiled on an Android device.
