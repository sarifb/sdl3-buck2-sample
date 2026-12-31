"""Run a packaged SDL sample on a local development host."""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile
import webbrowser

APP_ID = "com.sarifb.sdlmin"


def serve(site, port, browse):
    handler = partial(SimpleHTTPRequestHandler, directory=site)
    with ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
        url = f"http://127.0.0.1:{server.server_port}/"
        print(url, flush=True)
        if browse:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


def android(unsigned, signer, serial):
    adb = ["adb"] + (["-s", serial] if serial else [])
    sp.run([*adb, "get-state"], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        sp.run([sys.executable, signer, "local", tmp, unsigned], check=True)
        sp.run([*adb, "install", "-r", Path(tmp) / "sdl-min-debug.apk"], check=True)
    sp.run([*adb, "shell", "am", "start", "-S", "-W", "-n", APP_ID + "/.MainActivity"], check=True)


def simulator(bundle, device):
    os.environ["DEVELOPER_DIR"] = os.getenv("SDL_XCODE_DEVELOPER_DIR") or os.getenv(
        "DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
    sim = ["xcrun", "simctl"]
    data = json.loads(sp.check_output([*sim, "list", "devices", "available", "-j"]))
    choices = [d for runtime, devices in data["devices"].items() if ".iOS-" in runtime
               for d in devices if not device or device == d["udid"]]
    if not choices:
        sys.exit("No matching iOS simulator. Install an iOS runtime in Xcode and check xcrun simctl list devices.")
    chosen = min(choices, key=lambda d: (d["state"] != "Booted", not d["name"].startswith("iPhone")))
    udid = chosen["udid"]
    sp.run([*sim, "bootstatus", udid, "-b"], check=True)
    app = Path(os.environ["DEVELOPER_DIR"]) / "Applications/Simulator.app"
    sp.run(["open", app, "--args", "-CurrentDeviceUDID", udid], check=True)
    sp.run([*sim, "install", udid, bundle], check=True)
    sp.run([*sim, "launch", "--terminate-running-process", udid, APP_ID], check=True)


def main():
    platform, path, *args = sys.argv[1:]
    artifact = Path(path).resolve()
    parser = argparse.ArgumentParser(prog=f"buck2 run //:sdl-min-{platform} --")
    if platform == "web":
        parser.add_argument("--port", type=int, default=8000, help="use 0 for an available port")
        parser.add_argument("--no-browser", action="store_true")
        opts = parser.parse_args(args)
        if not 0 <= opts.port <= 65535:
            parser.error("port must be between 0 and 65535")
        serve(artifact, opts.port, not opts.no_browser)
    elif platform == "android":
        signer = args.pop(0)
        parser.add_argument("--serial", help="device serial from adb devices")
        android(artifact, signer, parser.parse_args(args).serial)
    elif platform == "ios-sim":
        parser.add_argument("--device", help="simulator UDID")
        simulator(artifact, parser.parse_args(args).device)
    elif platform == "windows":
        wine = shutil.which("wine64") or shutil.which("wine")
        if not wine:
            sys.exit("Wine is required. On x86_64 Linux use nix develop .#windows.")
        os.chdir(artifact)
        os.execv(wine, [wine, "sdl-min.exe", *args])
    else:
        sys.exit("The device bundle requires provisioning and signing. Run //:sdl-min-ios-sim for simulation.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, sp.CalledProcessError) as error:
        sys.exit(str(error))
