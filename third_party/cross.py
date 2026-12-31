"""Configure cross compilation and link the target application."""
import json
import os
import plistlib
from pathlib import Path
import re
import shlex
import shutil
import subprocess as sp
import sys
import tempfile


def configure(out, manifest, sdl, image, mixer, ttf, ft):
    out = Path(out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    sdl, image, mixer, ttf, ft = [Path(p).resolve() for p in (sdl, image, mixer, ttf, ft)]
    cmake = ["emcmake", "cmake"] if "EM_CACHE" in os.environ else [
        "cmake", "-DCMAKE_SYSTEM_NAME=Windows", "-DCMAKE_SYSTEM_PROCESSOR=x86_64",
        "-DCMAKE_RC_COMPILER=x86_64-w64-mingw32-windres",
        "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY", "-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY",
        "-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY",
    ]
    if os.getenv("MOBILE", "").startswith("ios"):
        cmake = ["cmake", "-DCMAKE_SYSTEM_NAME=iOS", "-DCMAKE_OSX_ARCHITECTURES=arm64",
                 "-DCMAKE_OSX_DEPLOYMENT_TARGET=15.0", "-DCMAKE_OSX_SYSROOT=" + os.environ["SDKROOT"],
                 "-DCMAKE_C_COMPILER_TARGET=" + os.environ["TRIPLE"],
                 "-DCMAKE_CXX_COMPILER_TARGET=" + os.environ["TRIPLE"],
                 "-DCMAKE_EXE_LINKER_FLAGS=--ld-path=" + os.environ["LD64"],
                 "-DCMAKE_AR=" + os.environ["LLVM"] + "/llvm-ar",
                 "-DCMAKE_RANLIB=" + os.environ["LLVM"] + "/llvm-ranlib"]
    elif os.getenv("MOBILE") == "android":
        cmake = ["cmake", "-DCMAKE_TOOLCHAIN_FILE=" + os.environ["NDK"] + "/build/cmake/android.toolchain.cmake",
                 "-DANDROID_ABI=arm64-v8a", "-DANDROID_PLATFORM=android-26",
                 "-DANDROID_STL=c++_static", "-DSDL_JAR=OFF"]
    units = []
    for src, name, options in [
        (sdl, "sdl", ["SDL_SHARED=OFF", "SDL_STATIC=ON", "SDL_TEST_LIBRARY=OFF",
                      "SDL_TESTS=OFF", "SDL_INSTALL=OFF", "SDL_EXAMPLES=OFF"]),
        (ft, "ft", ["FT_DISABLE_" + lib + "=ON" for lib in
                    ("ZLIB", "BZIP2", "PNG", "HARFBUZZ", "BROTLI")]),
    ]:
        build = out / name
        sp.check_call([*cmake, "-Wno-dev", "-G", "Ninja", "-S", src, "-B", build,
                       "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON", "-DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON",
                       "-DBUILD_SHARED_LIBS=OFF", "-DCMAKE_POLICY_VERSION_MINIMUM=3.5",
                       *["-D" + opt for opt in options]])
        for entry in json.loads((build / "compile_commands.json").read_text()):
            # FreeType adds DLL version resources even for static builds.
            if entry["file"].lower().endswith(".rc"):
                continue
            args = shlex.split(entry["command"])[1:]
            i = args.index("-o")
            del args[i:i+2]
            units.append(args)
    for src, flags in [
        (image, ["-DSDL_IMAGE_USE_COMMON_BACKEND", "-DLOAD_SVG", "-DLOAD_PNG"]),
        (mixer, ["-DDECODER_OGGVORBIS_STB", "-DDECODER_WAV"]),
        (ttf, ["-I" + str(out / "ft/include"), "-I" + str(ft / "include")]),
    ]:
        sources = re.findall(r"^\s+(src/\w+\.c)\s*$", (src / "CMakeLists.txt").read_text(), re.M)
        if not sources:
            raise ValueError(f"No sources in {src}")
        includes = ["-I" + str(d) for d in (sdl / "include", src / "include", src / "src")]
        for source in dict.fromkeys(sources):
            units.append([*flags, *includes, "-c", str(src / source)])
    Path(manifest).write_text(json.dumps(units))


def link(out, shell, *args):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    split = args.index("--")
    if os.getenv("MOBILE", "").startswith("ios"):
        frameworks = ("Foundation UIKit QuartzCore CoreGraphics CoreAudio AudioToolbox AVFoundation "
                      "CoreMedia CoreVideo CoreMotion CoreHaptics CoreBluetooth GameController Metal OpenGLES")
        sp.check_call([os.environ["CXX"], "-target", os.environ["TRIPLE"], "-isysroot", os.environ["SDKROOT"],
                       "--ld-path=" + os.environ["LD64"], "-Wl,-dead_strip", *args[split+1:],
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
        sp.check_call([os.environ["CXX"], "-static", "-s", "-mwindows", "-Wl,--no-insert-timestamp",
                       *args[split+1:], *["-l" + lib for lib in libs.split()], "-o", exe])
        for asset in args[:split]:
            shutil.copyfile(asset, out / Path(asset).name)
        return
    cmd = ["em++", "-O2", *args[split+1:], "-sALLOW_MEMORY_GROWTH=1",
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
        {"configure": configure, "link": link}[sys.argv[1]](*sys.argv[2:])
