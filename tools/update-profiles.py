"""Refresh pinned source metadata without running CMake during Buck builds."""
import argparse
import ast
from collections import defaultdict
import difflib
import hashlib
import json
from pathlib import Path
import re
import sys
import urllib.request

THIRD = Path(__file__).resolve().parents[1] / "third_party"
PROFILES = THIRD / "profiles.bzl"
PINS = THIRD / "deps.txt"
TARGETS = {"macos", "linux", "windows", "ios", "android", "web"}
ADDONS = {"SDL_image", "SDL_ttf", "SDL_mixer"}


def update_pin(name, revision):
    if not re.fullmatch("[0-9a-f]{40}", revision):
        raise ValueError("Provide the full lowercase Git revision")
    rows = PINS.read_text().splitlines()
    for i, row in enumerate(rows):
        if row.split()[0] != name:
            continue
        url = row.split()[1].rsplit("/", 1)[0] + "/" + revision
        with urllib.request.urlopen(url, timeout=90) as response:
            data = response.read()
        if not data.startswith(b"\x1f\x8b"):
            raise ValueError("Expected a gzip archive")
        rows[i] = " ".join([name, url, hashlib.sha256(data).hexdigest(),
                            hashlib.sha1(data).hexdigest(), str(len(data))])
        return "\n".join(rows) + "\n"
    raise ValueError(f"Unknown pin {name}")


def expand(groups):
    by_target = defaultdict(set)
    for targets, entries in groups.items():
        for target in targets.split():
            by_target[target].update(entries)
    return by_target


def group(mapping):
    owners = defaultdict(list)
    for target, entries in sorted(mapping.items()):
        for entry in entries:
            owners[entry].append(target)
    result = defaultdict(list)
    for entry, targets in sorted(owners.items()):
        result[" ".join(targets)].append(entry)
    return {k: result[k] for k in sorted(result, key=lambda k: (-len(k.split()), k))}


def import_build(target, directory, sources, features):
    if target not in TARGETS | {"freetype"}:
        raise ValueError(f"Unknown profile {target}")
    build = Path(directory)
    selected = set()
    for unit in json.loads((build / "compile_commands.json").read_text()):
        command = unit.get("command") or " ".join(unit["arguments"])
        marker = "FT2_BUILD_LIBRARY" if target == "freetype" else "USING_GENERATED_CONFIG_H"
        path = Path(unit["file"])
        if "-D" + marker not in command or "wayland-generated-protocols" in path.parts:
            continue
        if path.suffix not in {".c", ".m", ".cpp", ".mm"} or "src" not in path.parts:
            continue
        index = len(path.parts) - 1 - path.parts[::-1].index("src")
        selected.add(Path(*path.parts[index:]).as_posix())
    if target == "freetype":
        if "src/base/ftbase.c" not in selected:
            raise ValueError("Expected a FreeType compilation database")
        selected.add("src/base/ftsystem.c")
    else:
        if "src/SDL.c" not in selected:
            raise ValueError("Expected an SDL static compilation database")
        headers = list(build.glob("**/include-config-*/build_config/SDL_build_config.h"))
        if len(headers) != 1:
            raise ValueError("Expected one generated SDL configuration header")
        defines = set(re.findall(r"^#define\s+(\w+)[ \t]+1[ \t]*$", headers[0].read_text(), re.M))
        if not defines:
            raise ValueError("Empty feature selection")
        features[target] = defines
    sources[target] = selected


def refresh(args):
    old = PROFILES.read_text()
    tables = {node.targets[0].id: ast.literal_eval(node.value)
              for node in ast.parse(old).body if isinstance(node, ast.Assign)}
    sources = expand(tables["SOURCES"])
    features = expand(tables["FEATURES"])
    for target, directory in args.build:
        import_build(target, directory, sources, features)
    for name, directory in args.addon:
        if name not in ADDONS:
            raise ValueError(f"Unknown add-on {name}")
        root = Path(directory)
        paths = set(re.findall(r"^\s+(src/\w+\.c)\s*$", (root / "CMakeLists.txt").read_text(), re.M))
        if not paths or not all((root / p).is_file() for p in paths):
            raise ValueError(f"Unexpected source list for {name}")
        sources[name] = paths
    if args.sdl:
        protocols = sorted(p.stem for p in (args.sdl / "wayland-protocols").glob("*.xml"))
        if not protocols:
            raise ValueError("Missing SDL Wayland protocol XML files")
        tables["PROTOCOLS"] = protocols
        for target in TARGETS:
            for path in sources[target]:
                if not (args.sdl / path).is_file():
                    raise ValueError(f"{target} references missing {path}")
    tables.update(SOURCES=group(sources), FEATURES=group(features))
    text = old.split("SOURCES =")[0]
    for name, values in tables.items():
        formatted = re.sub(r"(?m)([\"\]])$", r"\1,", json.dumps(values, indent=4))
        text += name + " = " + formatted.rstrip(",") + "\n\n"
    return text.rstrip() + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pin", nargs=2, metavar=("PROJECT", "REVISION"))
    parser.add_argument("--build", nargs=2, action="append", default=[], metavar=("TARGET", "BUILD_DIR"))
    parser.add_argument("--addon", nargs=2, action="append", default=[], metavar=("PROJECT", "SOURCE_DIR"))
    parser.add_argument("--sdl", type=Path, help="check core sources and refresh Wayland protocols")
    parser.add_argument("--write", action="store_true", help="apply the diff instead of failing on drift")
    args = parser.parse_args()
    outputs = {PROFILES: refresh(args)}
    if args.pin:
        outputs[PINS] = update_pin(*args.pin)
    drift = False
    for path, new in outputs.items():
        old = path.read_text()
        if old != new:
            drift = True
            sys.stdout.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True),
                                                       fromfile=path.name, tofile=path.name))
            if args.write:
                path.write_text(new)
    return int(drift and not args.write)


if __name__ == "__main__":
    sys.exit(main())
