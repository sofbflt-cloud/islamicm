#!/usr/bin/env python3
"""Harden the generated Flutter Android shell for Muslim | M."""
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

# Android 11+ speech engines may be queried by the speech recognition plugin.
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

# llama_flutter_android requires Android API 26+; preserve that minimum
# requires Flutter 3.50 requires AGP 9.1.1, Gradle 9.3.1 and Kotlin Gradle Plugin 2.4.10. Keep this patch idempotent.
app_gradle = ANDROID_ROOT / "app/build.gradle.kts"
if app_gradle.exists():
    source = app_gradle.read_text(encoding="utf-8")
    source, count = re.subn(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 26", source, count=1)
    if count == 0:
        source, count = re.subn(r"minSdk\s*=\s*\d+", "minSdk = 26", source, count=1)
    if count == 0 and "minSdk" not in source:
        raise SystemExit("Could not locate minSdk in android/app/build.gradle.kts")
    app_gradle.write_text(source, encoding="utf-8")
else:
    app_gradle = ANDROID_ROOT / "app/build.gradle"
    if app_gradle.exists():
        source = app_gradle.read_text(encoding="utf-8")
        source, count = re.subn(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 26", source, count=1)
        if count == 0:
            source, count = re.subn(r"minSdkVersion\s+\d+", "minSdkVersion 26", source, count=1)
        if count == 0:
            raise SystemExit("Could not locate minSdkVersion in android/app/build.gradle")
        app_gradle.write_text(source, encoding="utf-8")
    else:
        raise SystemExit("No supported Android app Gradle file was generated")

settings_gradle = ANDROID_ROOT / "settings.gradle.kts"
if settings_gradle.exists():
    source = settings_gradle.read_text(encoding="utf-8")
    source, agp_count = re.subn(
        r'(id\("com\.android\.application"\)\s+version\s+")([^"]+)(")',
        r"\g<1>9.1.1\g<3>", source, count=1,
    )
    source, kotlin_count = re.subn(
        r'(id\("org\.jetbrains\.kotlin\.android"\)\s+version\s+")([^"]+)(")',
        r"\g<1>2.4.10\g<3>", source, count=1,
    )
    if agp_count == 0 or kotlin_count == 0:
        raise SystemExit("Could not update Android Gradle Plugin/Kotlin versions")
    settings_gradle.write_text(source, encoding="utf-8")
else:
    settings_gradle = ANDROID_ROOT / "settings.gradle"
    if not settings_gradle.exists():
        raise SystemExit("No supported Android settings Gradle file was generated")
    source = settings_gradle.read_text(encoding="utf-8")
    source, agp_count = re.subn(r"(com\.android\.application['\"]\) version ['\"])[^'\"]+", r"\g<1>9.1.1", source, count=1)
    source, kotlin_count = re.subn(r"(org\.jetbrains\.kotlin\.android['\"]\) version ['\"])[^'\"]+", r"\g<1>2.4.10", source, count=1)
    if agp_count == 0 or kotlin_count == 0:
        raise SystemExit("Could not update Android Gradle Plugin/Kotlin versions")
    settings_gradle.write_text(source, encoding="utf-8")

wrapper = ANDROID_ROOT / "gradle/wrapper/gradle-wrapper.properties"
if wrapper.exists():
    source = wrapper.read_text(encoding="utf-8")
    source, count = re.subn(
        r"distributionUrl=.*gradle-[0-9.]+-(?:all|bin)\.zip",
        "distributionUrl=https\\://services.gradle.org/distributions/gradle-9.3.1-all.zip",
        source,
        count=1,
    )
    if count == 0:
        raise SystemExit("Could not update Gradle wrapper distribution URL")
    wrapper.write_text(source, encoding="utf-8")

# Configure production APK signing only from runner-provided secret variables.
# No keystore file or password is written into the repository.
if app_gradle.name == "build.gradle.kts":
    gradle = app_gradle.read_text(encoding="utf-8")
    signing_header = """val releaseKeystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
val releaseStorePassword = System.getenv("ANDROID_STORE_PASSWORD")
val releaseKeyAlias = System.getenv("ANDROID_KEY_ALIAS")
val releaseKeyPassword = System.getenv("ANDROID_KEY_PASSWORD")
val hasReleaseSigning = !releaseKeystorePath.isNullOrBlank() &&
    !releaseStorePassword.isNullOrBlank() &&
    !releaseKeyAlias.isNullOrBlank() &&
    !releaseKeyPassword.isNullOrBlank() &&
    java.io.File(releaseKeystorePath).isFile

"""
    if "val hasReleaseSigning" not in gradle:
        if "android {" not in gradle:
            raise SystemExit("Could not locate android block for signing configuration")
        gradle = gradle.replace("android {", signing_header + "android {", 1)

    production_signing = """    signingConfigs {
        create("production") {
            if (hasReleaseSigning) {
                storeFile = file(releaseKeystorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

"""
    if 'create("production")' not in gradle:
        if "    buildTypes {" not in gradle:
            raise SystemExit("Could not locate buildTypes block for production signing")
        gradle = gradle.replace("    buildTypes {", production_signing + "    buildTypes {", 1)

    gradle, signing_count = re.subn(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = if (hasReleaseSigning) signingConfigs.getByName("production") else signingConfigs.getByName("debug")',
        gradle,
        count=1,
    )
    if signing_count == 0 and "signingConfig = if (hasReleaseSigning)" not in gradle:
        raise SystemExit("Could not configure the Android release signing selection")
    app_gradle.write_text(gradle, encoding="utf-8")
