"""Publish Buck compilation commands with the selected driver's implicit SDK paths."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def driver_options(compiler, flags, language, env):
    # clangd doesn't run Nix compiler wrappers or emcc. Ask the configured
    # driver for its effective target and include order once per language.
    driver = shutil.which(compiler, path=env["PATH"])
    if not driver:
        raise SystemExit(f"Compiler not found in SDK: {compiler}")
    probe = subprocess.run([driver, *flags, "-E", "-v", "-x", language, "-"],
                           env=env, input="", text=True, capture_output=True)
    if probe.returncode:
        raise SystemExit(probe.stderr)
    _, marker, search = probe.stderr.partition("#include <...> search starts here:")
    if not marker:
        raise SystemExit(f"No include paths reported by {driver}")
    target = re.search(r"^Target: (\S+)", probe.stderr, re.MULTILINE)
    extra = []
    if target and "-target" not in flags:
        extra.append("--target=" + target.group(1))
    for line in search.split("End of search list.")[0].splitlines():
        path = line.strip()
        if path.endswith(" (framework directory)"):
            extra.extend(["-iframework", path.removesuffix(" (framework directory)")])
        elif path.startswith("/"):
            extra.extend(["-isystem", path])
    return driver, extra


def main(manifest, native=None):
    root = Path(__file__).resolve().parents[1]
    data = json.loads(Path(manifest).read_text())
    commands = data["commands"]
    if native:
        commands.extend(json.loads(Path(native).read_text()))
    cache = {}
    env = dict(data["env"], HOME=os.environ["HOME"])
    for entry in commands:
        source = root / entry["file"]
        if not source.is_file():
            raise SystemExit(f"Missing compilation input: {source}")
        entry["directory"] = str(root)
        args = entry["arguments"]
        language = {".cpp": "c++", ".m": "objective-c", ".mm": "objective-c++"}.get(source.suffix, "c")
        key = args[0], language
        if key not in cache:
            cache[key] = driver_options(args[0], data["flags"], language, env)
        driver, extra = cache[key]
        entry["arguments"] = [driver, *args[1:], *extra]
    output = root / "compile_commands.json"
    with tempfile.NamedTemporaryFile("w", dir=root, delete=False) as tmp:
        json.dump(commands, tmp, indent=2)
        tmp.write("\n")
    os.replace(tmp.name, output)
    print(f"Wrote {len(commands)} commands to {output}")


if __name__ == "__main__":
    main(*sys.argv[1:])
