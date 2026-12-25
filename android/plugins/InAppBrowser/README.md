# InAppBrowser (Android plugin)

A full-screen WebView pushed over the Godot view, with a hard 15 second gate.

Why a WebView and not Chrome Custom Tabs: Custom Tabs runs the page in Chrome's
own activity. The host app cannot consume the back button, cannot hide the
toolbar and has no API to prevent the user leaving, so it cannot hold a lock.
A WebView inside the app can: this plugin consumes back, draws no chrome and
shows no exit control until its timer expires.

## Build

The AAR is not built in the project; it needs an Android SDK.

1. Install the Android SDK command line tools and accept the licences:
   `sdkmanager --licenses`, then `sdkmanager "platform-tools" "platforms;android-34" "build-tools;34.0.0"`
2. Copy `godot-lib.template_debug.aar` and `godot-lib.template_release.aar` from
   the Godot 4.8 export templates (`templates/android_source.zip`) into `libs/`.
3. From this directory: `gradle assembleRelease` (Gradle 8+, JDK 17).
4. Copy `build/outputs/aar/InAppBrowser-release.aar` next to `InAppBrowser.gdap`
   as `InAppBrowser.aar`.
5. In Godot: Project > Export > Android, tick the plugin in the Plugins tab,
   and make sure INTERNET permission is in the export.

## Behaviour

- `open(url, lock_seconds)` pushes the view, loads the url and starts the timer.
- While it is up, `onMainBackPressed()` returns true, so back does nothing.
- No toolbar, no close control; a small countdown sits at the top.
- When the timer expires the exit button appears; pressing it calls `close()`,
  removes the view and emits `browser_closed` back to GDScript.
- `isOpen()` lets the game check state.

## Known costs

- The plugin links against the Godot android library, so it must be rebuilt
  whenever the engine version changes.
- Some pages detect a WebView user agent or require Chrome-only APIs and will
  behave differently than they do in a real browser.
- Pages that fire `intent://` URLs (Play Store, external apps) do not open.
