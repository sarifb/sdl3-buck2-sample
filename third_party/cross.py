"""Link the target application."""
import os
import plistlib
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile


def link(mode, out, *args):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    if os.getenv("MOBILE") == "android":
        sp.check_call([os.environ["CXX"], "-shared", "-static-libstdc++", "-Wl,--no-undefined",
                       "-Wl,-soname,libmain.so", "-Wl,-z,max-page-size=16384", args[0], "-Wl,--whole-archive", *args[1:], "-Wl,--no-whole-archive",
                       "-landroid", "-llog", "-ldl", "-lOpenSLES", "-lEGL", "-lGLESv2", "-o", out / "libmain.so"])
        return
    if os.getenv("MOBILE", "").startswith("ios"):
        frameworks = ("Foundation UIKit QuartzCore CoreGraphics CoreAudio AudioToolbox AVFoundation "
                      "CoreMedia CoreVideo CoreMotion CoreHaptics CoreBluetooth GameController Metal OpenGLES")
        sp.check_call([os.environ["CXX"], "-target", os.environ["TRIPLE"], "-isysroot", os.environ["SDKROOT"],
                       "--ld-path=" + os.environ["LD64"], "-Wl,-dead_strip", "-ObjC", *args,
                       os.environ["IOS_RUNTIME"], *["-Wl,-framework," + f for f in frameworks.split()], "-o", out / "sdl-min"])
        return
    if "EM_CACHE" not in os.environ:
        exe = out / "sdl-min.exe"
        # SDL's Windows base libraries plus the DirectInput joystick backend.
        libs = "kernel32 user32 gdi32 winmm imm32 ole32 oleaut32 version uuid advapi32 setupapi shell32 dinput8"
        sp.check_call([os.environ["CXX"], "-static", *([] if mode == "debug" else ["-s"]), "-mwindows", "-Wl,--no-insert-timestamp",
                       *args, *["-l" + lib for lib in libs.split()], "-o", exe])
        return
    cmd = ["em++", {"debug": "-O0", "size": "-Oz", "release": "-O2"}[mode], *args, "-sALLOW_MEMORY_GROWTH=1",
           "-sFORCE_FILESYSTEM=1", "-sEXPORTED_RUNTIME_METHODS=callMain,FS_createPath,FS_createDataFile,addRunDependency,removeRunDependency", "-sENVIRONMENT=web", "-o", out / "sample.js"]
    sp.check_call(cmd)


def package(out, linked, shell, *assets):
    out = Path(out)
    shutil.copytree(linked, out, dirs_exist_ok=True)
    if "EM_CACHE" in os.environ:
        packager = Path(os.environ["EM_CACHE"]).parent / "tools/file_packager.py"
        files = [str(Path(a).resolve()) + "@/" + Path(a).name for a in assets]
        sp.check_call([sys.executable, packager, "sample.data", "--preload", *files,
                       "--js-output=assets.js"], cwd=out)
        shutil.copyfile(shell, out / "index.html")
        return
    for asset in assets:
        shutil.copyfile(asset, out / Path(asset).name)
    if os.getenv("MOBILE", "").startswith("ios"):
        info = dict(CFBundleExecutable="sdl-min", CFBundleName="SDL Sample",
                    CFBundleIdentifier="com.sarifb.sdlmin", CFBundlePackageType="APPL",
                    CFBundleVersion="1", CFBundleShortVersionString="1.0", MinimumOSVersion="15.0",
                    LSRequiresIPhoneOS=True, UIDeviceFamily=[1, 2], UILaunchScreen={},
                    CFBundleSupportedPlatforms=["iPhoneSimulator" if os.environ["MOBILE"] == "ios-sim" else "iPhoneOS"])
        (out / "Info.plist").write_bytes(plistlib.dumps(info))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        # The Nix toolchain's sysroot is immutable. Keep any generated system
        # libraries private to the action that needs them.
        if sys.argv[1] == "link" and "EM_CACHE" in os.environ:
            shutil.copytree(os.environ["EM_CACHE"], Path(tmp) / "cache", copy_function=shutil.copyfile)
            for directory, _, _ in os.walk(Path(tmp) / "cache"):
                Path(directory).chmod(0o755)
            os.environ["EM_CACHE"] = str(Path(tmp) / "cache")
        {"link": link, "package": package}[sys.argv[1]](*sys.argv[2:])
