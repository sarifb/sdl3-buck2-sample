"""Configure cross compilation and link browser or x86_64 Windows artifacts."""
import json
import os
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
