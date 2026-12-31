"""Expose only Nix tool paths and compiler settings to Buck actions."""
import ast
import sys
import json
import os
import shlex
import subprocess
from pathlib import Path

env = {k: v for k, v in os.environ.items()
       if k.startswith(("NIX_CFLAGS", "NIX_LDFLAGS", "NIX_CC", "NIX_BINTOOLS", "NIX_HARDENING", "PKG_CONFIG", "MACOSX_DEPLOYMENT", "SDKROOT"))
       or k in ("CC", "CXX", "AR")}
env["PATH"] = os.environ["SDL_NATIVE_PATH"]
pins = dict((name, [url, sha, sha1, int(size)]) for name, url, sha, sha1, size in
            (line.split() for line in Path(sys.argv[1]).read_text().splitlines()))
mobile = {}
if os.getenv("SDL_IOS_SDK"):
    for platform, sdk in [("ios", "SDL_IOS_SDK"), ("ios-sim", "SDL_SIM_SDK")]:
        mobile[platform] = {
            "IOS_RUNTIME": os.environ[sdk.replace("_SDK", "_RT")],
            "SDKROOT": os.environ[sdk], "LLVM": os.environ["SDL_IOS_LLVM"],
            "LD64": os.environ["SDL_IOS_LD"],
            "CC": os.environ["SDL_IOS_BIN"] + "/clang",
            "CXX": os.environ["SDL_IOS_BIN"] + "/clang++",
        }
if os.getenv("SDL_ANDROID_JAR"):
    ndk = Path(os.environ["ANDROID_NDK_HOME"])
    tools = next((ndk / "toolchains/llvm/prebuilt").glob("*/bin"))
    compiler = str(tools / "aarch64-linux-android26-clang")
    mobile["android"] = {
        "CC": compiler, "CXX": compiler + "++",
        "JAVA_HOME": os.environ["JAVA_HOME"], "ANDROID_JAR": os.environ["SDL_ANDROID_JAR"],
        "BUILD_TOOLS": os.environ["SDL_ANDROID_TOOLS"],
    }


def ttf_flags(flag):
    if os.environ["SDL_NATIVE"] != "1":
        return []
    return shlex.split(subprocess.check_output(
        ["pkg-config", flag, "freetype2", "harfbuzz", "plutosvg"], text=True))


settings = dict(TTF_CFLAGS=ttf_flags("--cflags"), TTF_LIBS=ttf_flags("--libs"),
                NATIVE=env, MOBILE=mobile, MINGW=os.environ["SDL_MINGW"],
                EM=os.environ["SDL_EMSCRIPTEN"], CROSS_PATH=os.environ["SDL_CROSS_PATH"],
                LIB_PATHS=json.loads(os.environ["SDL_NIX_PATHS"]), PINS=pins,
                CACHE=os.getenv("SDL_CACHE", ""))
# Coldeer exports literal assignments. Never evaluate code from a toolchain.
for node in ast.parse(Path(sys.argv[2]).read_text()).body:
    if not isinstance(node, ast.Assign) or len(node.targets) != 1:
        raise ValueError("Expected a literal assignment in Coldeer toolchain definitions")
    settings[node.targets[0].id] = ast.literal_eval(node.value)
Path(sys.argv[3]).write_text("[sample]\nsdk = " + json.dumps(settings, sort_keys=True) + "\n")
