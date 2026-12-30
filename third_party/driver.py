"""Prepare native Buck actions from SDL's platform probes. Never build via CMake."""
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess as sp
import sys
import tempfile


def extract(archive, digest, out):
    if hashlib.sha256(Path(archive).read_bytes()).hexdigest() != digest:
        raise ValueError(f"Incorrect SHA256 for {archive}")
    Path(out).mkdir(parents=True, exist_ok=True)
    sp.check_call(["tar", "-xzf", archive, "--strip-components=1", "-C", out])


def pkg(flag):
    return shlex.split(sp.check_output(["pkg-config", flag, "freetype2", "harfbuzz", "plutosvg"], text=True))


def configure(src, cfg, units, link):
    src, cfg = Path(src).resolve(), Path(cfg).resolve()
    cfg.mkdir(parents=True, exist_ok=True)
    flags = []
    commands = []
    if (src / "include/SDL3").exists():
        # A probe executable exposes SDL's transitive framework/system link flags.
        (cfg / "probe.c").touch()
        (cfg / "CMakeLists.txt").write_text(f"""
cmake_minimum_required(VERSION 3.20)
project(probe C)
add_subdirectory("{src}" core)
add_executable(probe probe.c)
target_link_libraries(probe PRIVATE SDL3::SDL3-static)
""")
        build = cfg / "build"
        sp.check_call(["cmake", "-Wno-dev", "-G", "Ninja", "-S", cfg, "-B", build,
                       "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON", "-DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON", "-DSDL_STATIC=ON",
                       "-DSDL_SHARED=OFF", "-DSDL_TEST_LIBRARY=OFF", "-DSDL_INSTALL=OFF",
                       "-DSDL_WAYLAND_SHARED=OFF", "-DSDL_X11_SHARED=OFF", "-DSDL_ALSA_SHARED=OFF",
                       "-DSDL_PULSEAUDIO_SHARED=OFF"])
        protocols = build / "core/wayland-generated-protocols"
        if protocols.exists():
            for xml in sorted((src / "wayland-protocols").glob("*.xml")):
                for mode, suffix in [("client-header", "-client-protocol.h"), ("private-code", "-protocol.c")]:
                    sp.check_call(["wayland-scanner", mode, xml, protocols / (xml.stem + suffix)])
        for entry in json.loads((build / "compile_commands.json").read_text()):
            if entry["file"].endswith("/probe.c"):
                continue
            args = shlex.split(entry["command"])[1:]
            i = args.index("-o")
            del args[i:i+2]
            commands.append(args)
        result = sp.check_output(["ninja", "-C", build, "-t", "commands", "probe"], text=True)
        args = shlex.split(result.splitlines()[-1])
        flags = args[next(i for i, a in enumerate(args) if a.endswith("/libSDL3.a")) + 1:]
        if "&&" in flags:
            flags = flags[:flags.index("&&")]
    else:
        text = (src / "CMakeLists.txt").read_text()
        sources = re.findall(r"^\s+(src/[\w]+\.c)\s*$", text, re.M)
        includes = ["-I" + str(src / "include"), "-I" + str(src / "src")]
        if "src/SDL_ttf.c" in sources:
            includes.extend(pkg("--cflags"))
            flags = pkg("--libs")
        commands = [includes + ["-c", str(src / s)] for s in dict.fromkeys(sources)]
    if not commands:
        raise ValueError("No sources found")
    Path(units).write_text(json.dumps(commands))
    Path(link).write_text(json.dumps(flags))


def link(out, main, *deps):
    args = [os.environ["CXX"], "-std=c++20", "-O2", main, "-o", out]
    flags = []
    for src, metadata, lib in zip(*[iter(deps)] * 3):
        args.extend(["-I" + src + "/include", lib])
        flags.extend(json.loads(Path(metadata).read_text()))
    sp.check_call(args + flags)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        os.environ["HOME"] = tmp
        {"extract": extract, "configure": configure, "link": link}[sys.argv[1]](*sys.argv[2:])
