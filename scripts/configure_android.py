#!/usr/bin/env python3
"""Prepare the generated Android shell for Muslim | M and its local model runtime."""
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
ANDROID_ROOT = ROOT / "mobile" / "android"
MANIFEST = ANDROID_ROOT / "app/src/main/AndroidManifest.xml"
ANDROID = "{http://schemas.android.com/apk/res/android}"

if not MANIFEST.exists():
    raise SystemExit(f"Android manifest not found: {MANIFEST}")

ET.register_namespace("android", "http://schemas.android.com/apk/res/android")
tree = ET.parse(MANIFEST)
root = tree.getroot()

permissions = {
    "android.permission.INTERNET",
    "android.permission.CAMERA",
    "android.permission.RECORD_AUDIO",
}
existing = {node.get(ANDROID + "name") for node in root.findall("uses-permission")}
for permission in sorted(permissions - existing):
    ET.SubElement(root, "uses-permission", {ANDROID + "name": permission})

application = root.find("application")
if application is None:
    raise SystemExit("Manifest has no application node")
application.set(ANDROID + "label", "مسلم | م")
application.set(ANDROID + "usesCleartextTraffic", "false")

queries = root.find("queries")
if queries is None:
    queries = ET.SubElement(root, "queries")
recognition_action = "android.speech.RecognitionService"
query_exists = any(
    intent.find("action") is not None
    and intent.find("action").get(ANDROID + "name") == recognition_action
    for intent in queries.findall("intent")
)
if not query_exists:
    intent = ET.SubElement(queries, "intent")
    ET.SubElement(intent, "action", {ANDROID + "name": recognition_action})

tree.write(MANIFEST, encoding="utf-8", xml_declaration=True)

app_gradle = ANDROID_ROOT / "app/build.gradle.kts"
if app_gradle.exists():
    source = app_gradle.read_text(encoding="utf-8")
    source, count = re.subn(
        r"minSdk\s*=\s*flutter\.minSdkVersion",
        "minSdk = 26",
        source,
        count=1,
    )
    if count == 0:
        source, count = re.subn(r"minSdk\s*=\s*\d+", "minSdk = 26", source, count=1)
    if count == 0:
        raise SystemExit("Could not set minSdk to Android API 26 for llama.cpp")
    app_gradle.write_text(source, encoding="utf-8")
else:
    app_gradle = ANDROID_ROOT / "app/build.gradle"
    if not app_gradle.exists():
        raise SystemExit("No supported Android app Gradle file was generated")
    source = app_gradle.read_text(encoding="utf-8")
    source, count = re.subn(
        r"minSdkVersion\s+flutter\.minSdkVersion",
        "minSdkVersion 26",
        source,
        count=1,
    )
    if count == 0:
        source, count = re.subn(r"minSdkVersion\s+\d+", "minSdkVersion 26", source, count=1)
    if count == 0:
        raise SystemExit("Could not set minSdkVersion to Android API 26")
    app_gradle.write_text(source, encoding="utf-8")

settings_gradle = ANDROID_ROOT / "settings.gradle.kts"
if settings_gradle.exists():
    source = settings_gradle.read_text(encoding="utf-8")
    source, agp_count = re.subn(
        r'(id\("com\.android\.application"\)\s+version\s+")[^"]+(")',
        r"\g<1>9.1.1\g<2>",
        source,
        count=1,
    )
    if agp_count == 0:
        raise SystemExit("Could not set Android Gradle Plugin to 9.1.1")
    source, kotlin_count = re.subn(
        r'(id\("(?:org\.jetbrains\.kotlin\.android|kotlin-android)"\)\s+version\s+")[^"]+(")',
        r"\g<1>2.4.10\g<2>",
        source,
        count=1,
    )
    settings_gradle.write_text(source, encoding="utf-8")
elif (ANDROID_ROOT / "settings.gradle").exists():
    settings_gradle = ANDROID_ROOT / "settings.gradle"
    source = settings_gradle.read_text(encoding="utf-8")
    source, agp_count = re.subn(
        r'(com\.android\.application[\'"]\)\s+version\s+[\'"])[^\'"]+',
        r"\g<1>9.1.1",
        source,
        count=1,
    )
    if agp_count == 0:
        raise SystemExit("Could not set Android Gradle Plugin to 9.1.1")
    source, kotlin_count = re.subn(
        r'(org\.jetbrains\.kotlin\.android[\'"]\)\s+version\s+[\'"])[^\'"]+',
        r"\g<1>2.4.10",
        source,
        count=1,
    )
    settings_gradle.write_text(source, encoding="utf-8")
else:
    raise SystemExit("No supported Android settings Gradle file was generated")

# AGP 9 has built-in Kotlin enabled by default. If the generated project still
# applies KGP explicitly, turn off built-in Kotlin and keep a supported KGP.
if kotlin_count:
    properties = ANDROID_ROOT / "gradle.properties"
    current = properties.read_text(encoding="utf-8") if properties.exists() else ""
    if "android.builtInKotlin=" not in current:
        current += "\nandroid.builtInKotlin=false\n"
    else:
        current = re.sub(
            r"android\.builtInKotlin\s*=\s*true",
            "android.builtInKotlin=false",
            current,
        )
    properties.write_text(current, encoding="utf-8")

wrapper = ANDROID_ROOT / "gradle/wrapper/gradle-wrapper.properties"
if not wrapper.exists():
    raise SystemExit("Gradle wrapper properties were not generated")
source = wrapper.read_text(encoding="utf-8")
source, count = re.subn(
    r"distributionUrl=.*gradle-[0-9.]+-(?:all|bin)\.zip",
    "distributionUrl=https\\://services.gradle.org/distributions/gradle-9.3.1-all.zip",
    source,
    count=1,
)
if count == 0:
    raise SystemExit("Could not set Gradle wrapper to 9.3.1")
wrapper.write_text(source, encoding="utf-8")

print("Android app label, permissions, API 26, AGP 9.1.1, Gradle 9.3.1 and Kotlin configuration are ready.")
