"""Build a debug APK with the SDK build tools, SDL Java sources and a linked native library."""
import os
from pathlib import Path
import subprocess as sp
import sys
import tempfile
import zipfile


def package(out, linked, sdl, manifest, activity, *assets):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    jar = os.environ["ANDROID_JAR"]
    java = Path(sdl) / "android-project/app/src/main/java"
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        work = Path(tmp)
        lib = Path(linked) / "libmain.so"
        classes = work / "classes"
        classes.mkdir()
        sp.check_call(["javac", "-encoding", "UTF-8", "-source", "8", "-target", "8",
                       "-bootclasspath", jar, "-d", classes, activity, *sorted(java.rglob("*.java"))])
        sp.check_call(["d8", "--min-api", "26", "--lib", jar, "--output", work,
                       *sorted(classes.rglob("*.class"))])
        raw = work / "raw.apk"
        sp.check_call(["aapt2", "link", "-I", jar, "--manifest", manifest, "-o", raw])
        with zipfile.ZipFile(raw, "a", compression=zipfile.ZIP_DEFLATED, strict_timestamps=False) as apk:
            for path, dest in [(work / "classes.dex", "classes.dex"), (lib, "lib/arm64-v8a/libmain.so"),
                               *((Path(asset), "assets/" + Path(asset).name) for asset in assets)]:
                apk.writestr(zipfile.ZipInfo(dest), path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)
        aligned = out / "unsigned.apk"
        sp.check_call(["zipalign", "4", raw, aligned])


def sign(out, unsigned, key=None):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    aligned = Path(unsigned) / "unsigned.apk"
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        work = Path(tmp)
        key = key or work / "debug.jks"
        if not key.exists():
            sp.check_call(["keytool", "-genkeypair", "-keystore", key, "-alias", "debug",
                           "-storepass", "android", "-keypass", "android", "-keyalg", "RSA",
                           "-validity", "3650", "-dname", "CN=Android Debug"])
        result = out / "sdl-min-debug.apk"
        sp.check_call(["apksigner", "sign", "--ks", key, "--ks-pass", "pass:android",
                       "--v4-signing-enabled", "false", "--out", result, aligned])
        sp.check_call(["apksigner", "verify", result])


def local(out, unsigned):
    # Reuse a user-local debug identity for adb install -r across edits.
    directory = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "sdl-min"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    sign(out, unsigned, directory / "debug.jks")


if __name__ == "__main__":
    {"package": package, "sign": sign, "local": local}[sys.argv[1]](*sys.argv[2:])
