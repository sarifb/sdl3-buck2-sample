"""Expose only Nix tool paths and compiler settings to Buck actions."""
import json
import os
from pathlib import Path

env = {k: v for k, v in os.environ.items()
       if k.startswith(("NIX_CFLAGS", "NIX_LDFLAGS", "NIX_CC", "NIX_BINTOOLS", "NIX_HARDENING", "PKG_CONFIG", "CMAKE_PREFIX", "MACOSX_DEPLOYMENT", "SDKROOT"))
       or k in ("CC", "CXX", "AR")}
env["PATH"] = ":".join(p for p in os.environ["PATH"].split(":") if p.startswith("/nix/store/"))
pins = dict((name, [url, sha, sha1, int(size)]) for name, url, sha, sha1, size in
            (line.split() for line in Path("third_party/deps.txt").read_text().splitlines()))
Path(".buckconfig.local").write_text("[sdl]\n  env = " + json.dumps(env) +
    "\n  mingw = " + os.environ["SDL_MINGW"] +
    "\n  emscripten = " + os.environ["SDL_EMSCRIPTEN"] + "\n  cross_path = " + os.environ["SDL_CROSS_PATH"] +
    "\n  nix_paths = " + os.environ["SDL_NIX_PATHS"] +
    "\n  pins = " + json.dumps(pins) + "\n  cache = " + os.getenv("SDL_CACHE", "") + "\n")
