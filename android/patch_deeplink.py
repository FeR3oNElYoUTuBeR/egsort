#!/usr/bin/env python3
"""Add the vortx://invite deep-link filter to the generated Android manifests.

Godot writes android/build/src/<sourceSet>/AndroidManifest.xml on every export, so
this runs after each export and before the Gradle build. It inserts the filter
INSIDE the existing launcher alias (never a second alias: the merger rejects a
duplicate) and is idempotent.

    python3 android/patch_deeplink.py android/build/src/release/AndroidManifest.xml
"""
import sys

FILTER = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="vortx" android:host="invite" />
            </intent-filter>
"""


def patch(path: str) -> bool:
    with open(path, encoding="utf-8") as f:
        src = f.read()
    if 'android:scheme="vortx"' in src:
        return False
    j = src.find("</activity-alias>")
    if j < 0:
        raise SystemExit("no launcher alias in " + path)
    src = src[:j] + FILTER + "        " + src[j:]
    with open(path, "w", encoding="utf-8") as f:
        f.write(src)
    return True


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "android/build/src/release/AndroidManifest.xml"
    print(("patched " if patch(target) else "already patched ") + target)
