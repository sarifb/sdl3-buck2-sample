"""Build a debug APK with the SDK build tools, SDL Java sources and Buck objects."""
import os
from pathlib import Path
import subprocess as sp
import sys
import tempfile
import zipfile


def package(out, sdl, manifest, activity, *args):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    split = args.index("--")
    jar = os.environ["ANDROID_JAR"]
    java = Path(sdl) / "android-project/app/src/main/java"
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        work = Path(tmp)
        lib = work / "libmain.so"
        sp.check_call([os.environ["CXX"], "-shared", "-static-libstdc++", "-Wl,--no-undefined",
                       "-Wl,-soname,libmain.so", "-Wl,-z,max-page-size=16384", args[split+1], "-Wl,--whole-archive", *args[split+2:], "-Wl,--no-whole-archive",
                       "-landroid", "-llog", "-ldl", "-lOpenSLES", "-lEGL", "-lGLESv2", "-o", lib])
        classes = work / "classes"
        classes.mkdir()
        sp.check_call(["javac", "-encoding", "UTF-8", "-source", "8", "-target", "8",
                       "-bootclasspath", jar, "-d", classes, activity, *sorted(java.rglob("*.java"))])
        sp.check_call(["d8", "--min-api", "26", "--lib", jar, "--output", work,
                       *sorted(classes.rglob("*.class"))])
        raw = work / "raw.apk"
        sp.check_call(["aapt2", "link", "-I", jar, "--manifest", manifest, "-o", raw])
        with zipfile.ZipFile(raw, "a", compression=zipfile.ZIP_DEFLATED, strict_timestamps=False) as apk:
            apk.write(work / "classes.dex", "classes.dex")
            apk.write(lib, "lib/arm64-v8a/libmain.so")
            for asset in args[:split]:
                apk.write(asset, "assets/" + Path(asset).name)
        aligned = work / "aligned.apk"
        sp.check_call(["zipalign", "4", raw, aligned])
        key = work / "debug.jks"
        sp.check_call(["keytool", "-genkeypair", "-keystore", key, "-alias", "debug",
                       "-storepass", "android", "-keypass", "android", "-keyalg", "RSA",
                       "-validity", "365", "-dname", "CN=Android Debug"])
        result = out / "sdl-min-debug.apk"
        sp.check_call(["apksigner", "sign", "--ks", key, "--ks-pass", "pass:android",
                       "--v4-signing-enabled", "false", "--out", result, aligned])
        sp.check_call(["apksigner", "verify", result])


if __name__ == "__main__":
    package(*sys.argv[1:])
