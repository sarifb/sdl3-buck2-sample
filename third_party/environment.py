"""Expose only Nix tool paths and compiler settings to Buck actions."""
import json
import os
import shlex
import subprocess
from pathlib import Path

env = {k: v for k, v in os.environ.items()
       if k.startswith(("NIX_CFLAGS", "NIX_LDFLAGS", "NIX_CC", "NIX_BINTOOLS", "NIX_HARDENING", "PKG_CONFIG", "MACOSX_DEPLOYMENT", "SDKROOT"))
       or k in ("CC", "CXX", "AR")}
env["PATH"] = ":".join(p for p in os.environ["PATH"].split(":") if p.startswith("/nix/store/"))
pins = dict((name, [url, sha, sha1, int(size)]) for name, url, sha, sha1, size in
            (line.split() for line in Path("third_party/deps.txt").read_text().splitlines()))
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
        "CC": compiler, "CXX": compiler + "++", "NDK": str(ndk),
        "JAVA_HOME": os.environ["JAVA_HOME"], "ANDROID_JAR": os.environ["SDL_ANDROID_JAR"],
        "BUILD_TOOLS": os.environ["SDL_ANDROID_TOOLS"],
    }
# Keep the Nix inputs in the generated toolchain cell, separate from user config.
def ttf_flags(flag):
    if not os.getenv("PKG_CONFIG_PATH"):
        return []
    return shlex.split(subprocess.check_output(
        ["pkg-config", flag, "freetype2", "harfbuzz", "plutosvg"], text=True))


settings = dict(TTF_CFLAGS=ttf_flags("--cflags"), TTF_LIBS=ttf_flags("--libs"),
                NATIVE=env, MOBILE=mobile, MINGW=os.environ["SDL_MINGW"],
                EM=os.environ["SDL_EMSCRIPTEN"], CROSS_PATH=os.environ["SDL_CROSS_PATH"],
                LIB_PATHS=json.loads(os.environ["SDL_NIX_PATHS"]), PINS=pins,
                CACHE=os.getenv("SDL_CACHE", ""))
Path(".coldeer/generated/sdk.bzl").write_text(
    "".join(f"{key} = {json.dumps(value, sort_keys=True)}\n" for key, value in settings.items()))
