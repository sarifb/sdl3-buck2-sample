import hashlib
from pathlib import Path
import subprocess as sp
import sys


def extract(archive, digest, out):
    if hashlib.sha256(Path(archive).read_bytes()).hexdigest() != digest:
        raise ValueError(f"Incorrect SHA256 for {archive}")
    Path(out).mkdir(parents=True, exist_ok=True)
    sp.check_call(["tar", "-xzf", archive, "--strip-components=1", "-C", out])


def wayland(src, out):
    Path(out).mkdir(parents=True, exist_ok=True)
    for xml in sorted((Path(src) / "wayland-protocols").glob("*.xml")):
        for mode, suffix in [("client-header", "-client-protocol.h"), ("private-code", "-protocol.c")]:
            sp.check_call(["wayland-scanner", mode, xml, Path(out) / (xml.stem + suffix)])


if __name__ == "__main__":
    {"extract": extract, "wayland": wayland}[sys.argv[1]](*sys.argv[2:])
