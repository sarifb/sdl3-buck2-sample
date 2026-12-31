"""Link the target application."""
import os
import plistlib
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile


def link(out, shell, *args):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    split = args.index("--")
    if os.getenv("MOBILE", "").startswith("ios"):
        frameworks = ("Foundation UIKit QuartzCore CoreGraphics CoreAudio AudioToolbox AVFoundation "
                      "CoreMedia CoreVideo CoreMotion CoreHaptics CoreBluetooth GameController Metal OpenGLES")
        sp.check_call([os.environ["CXX"], "-target", os.environ["TRIPLE"], "-isysroot", os.environ["SDKROOT"],
                       "--ld-path=" + os.environ["LD64"], "-Wl,-dead_strip", "-ObjC", *args[split+1:],
                       os.environ["IOS_RUNTIME"], *["-Wl,-framework," + f for f in frameworks.split()], "-o", out / "sdl-min"])
        for asset in args[:split]:
            shutil.copyfile(asset, out / Path(asset).name)
        info = dict(CFBundleExecutable="sdl-min", CFBundleName="SDL Sample",
                    CFBundleIdentifier="com.sarifb.sdlmin", CFBundlePackageType="APPL",
                    CFBundleVersion="1", CFBundleShortVersionString="1.0", MinimumOSVersion="15.0",
                    LSRequiresIPhoneOS=True, UIDeviceFamily=[1, 2], UILaunchScreen={},
                    CFBundleSupportedPlatforms=["iPhoneSimulator" if os.environ["MOBILE"] == "ios-sim" else "iPhoneOS"])
        (out / "Info.plist").write_bytes(plistlib.dumps(info))
        return
    if shell == "-":
        exe = out / "sdl-min.exe"
        # SDL's Windows base libraries plus the DirectInput joystick backend.
        libs = "kernel32 user32 gdi32 winmm imm32 ole32 oleaut32 version uuid advapi32 setupapi shell32 dinput8"
        sp.check_call([os.environ["CXX"], "-static", *([] if sys.argv[1] == "debug" else ["-s"]), "-mwindows", "-Wl,--no-insert-timestamp",
                       *args[split+1:], *["-l" + lib for lib in libs.split()], "-o", exe])
        for asset in args[:split]:
            shutil.copyfile(asset, out / Path(asset).name)
        return
    cmd = ["em++", {"debug": "-O0", "size": "-Oz", "release": "-O2"}[sys.argv[1]], *args[split+1:], "-sALLOW_MEMORY_GROWTH=1",
           "-sEXPORTED_RUNTIME_METHODS=callMain", "-sENVIRONMENT=web", "-o", out / "sample.js"]
    for asset in args[:split]:
        cmd += ["--preload-file", asset + "@/" + Path(asset).name]
    sp.check_call(cmd)
    shutil.copyfile(shell, out / "index.html")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        # The Nix toolchain's sysroot is immutable. Keep any generated system
        # libraries private to the action that needs them.
        if "EM_CACHE" in os.environ:
            shutil.copytree(os.environ["EM_CACHE"], Path(tmp) / "cache", copy_function=shutil.copyfile)
            for directory, _, _ in os.walk(Path(tmp) / "cache"):
                Path(directory).chmod(0o755)
            os.environ["EM_CACHE"] = str(Path(tmp) / "cache")
        link(*sys.argv[2:])
