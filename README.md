# sdl3-buck2-sample

This C++20 sample builds SDL3, SDL_image, SDL_mixer and SDL_ttf from
pinned source archives. Buck2 compiles the application and its dependencies,
Nix supplies the toolchains and SDKs, and Coldeer packages the desktop app.
See [the application](src/main.cpp) and [its Buck2 targets](BUCK).

## Quick start

From a normal clone on macOS (Apple Silicon) or Linux (x86_64 or ARM64), run these
commands at the project root with Nix flakes enabled.

```sh
nix build
./result/bin/sdl-min
```

For incremental development, use the locked shell.

```sh
nix develop
buck2 build //:sdl-min --show-output
buck2 run //:sdl-min
```

## Supported targets

| Target | Build host | Buck2 target |
| --- | --- | --- |
| macOS ARM64 | Apple Silicon macOS | `//:sdl-min` |
| Linux x86_64 or ARM64 | Linux on the matching architecture | `//:sdl-min` |
| WebAssembly | macOS or Linux | `//:sdl-min-web` |
| Windows x86_64 | Linux x86_64 or ARM64 | `//:sdl-min-windows` |
| Android ARM64 | Apple Silicon macOS or x86_64 Linux | `//:sdl-min-android` |
| iOS ARM64 | Apple Silicon macOS with Xcode | `//:sdl-min-ios` |
| iOS Simulator ARM64 | Apple Silicon macOS with Xcode | `//:sdl-min-ios-sim` |

### Running cross targets

Use the shell for the desired platform. The web launcher binds to localhost
and opens the default browser. Stop it with Ctrl+C. For a headless server use
`buck2 run //:sdl-min-web -- --no-browser --port 0` and follow the printed URL.

```sh
nix develop -c buck2 run //:sdl-min-web
nix develop .#windows -c buck2 run //:sdl-min-windows
nix develop --impure .#ios -c buck2 run //:sdl-min-ios-sim
```

The Windows shell provides Wine on x86_64 Linux. The simulator launcher uses
Xcode and an installed iOS runtime. It prefers a booted simulator or boots
an available iPhone. Pass `-- --device UDID` to select one. Physical iOS
hardware requires a signed, provisioned device bundle.

### Tests and benchmarks

Run the native examples on macOS or Linux. Both use SDL rectangle functions
directly and need no window, audio device or application assets.

```sh
nix develop
buck2 test //tests:
buck2 run //benchmarks:all
```

Both targets link the Buck2 library [`//common:visibility`](common/BUCK).
The `VisiblePixels` test checks the pixel count for a fully visible, partially
visible and offscreen sprite. To benchmark the same [C++ function](common/visibility.cpp)
in all three cases, run

```sh
buck2 run //benchmarks:all -- --benchmark_filter=BM_VisiblePixels
```

[The GoogleTest examples](tests/rect_test.cpp) also check how a sprite is clipped
at the viewport boundary and whether touching edges count as overlap.
[The Google Benchmark example](benchmarks/rect_benchmark.cpp) measures the
same clipping operation at three horizontal positions. To run just the
partially visible case and save JSON, use

```sh
buck2 run //benchmarks:all -- --benchmark_filter='BM_ClipSprite/390$' \
  --benchmark_out=build-results.json --benchmark_out_format=json
```

Buck2 builds GoogleTest 1.17.0 and Google Benchmark 1.9.4 from pinned
archives using the rules in `third_party/BUCK`. These dependencies are
included in native development tooling and stay out of the application
binary. CI runs both tests and a short benchmark without timing thresholds.

### C++ formatting and linting

```sh
nix develop
buck2 run //:fmt
buck2 run //:lint
```

`fmt` applies `.clang-format` in place to C++ sources and headers under
`src/` and to the example test and benchmark. Native `lint` and `compdb`
include both examples. Cross builds cover only the application and its
dependencies. Lint uses `.clang-tidy` and generates a temporary compilation
database, leaving your editor's database unchanged. To lint a cross build,
use the appropriate SDK shell and pass a platform, for example
`buck2 run //:lint --target-platforms //platforms:wasm32`.

### Clangd and editor integration

The development shell includes clangd. Set your editor's language server
executable to `tools/sdl-clangd` when launching the editor from `nix develop`.
The launcher regenerates `compile_commands.json` before starting clangd.
Editors outside the shell can use `nix` with arguments
`develop -c tools/sdl-clangd` from the repository root.

To generate the database on demand or check a translation unit, run

```sh
nix develop
buck2 run //:compdb
clangd --check=src/main.cpp
buck2 run //:compdb --target-platforms //platforms:wasm32 -c sample.mode=debug
```

The database includes application and third-party sources, generated headers,
and target-specific system includes. Each invocation replaces the ignored
root database. Regenerate after changing build settings, updating pins or
cleaning Buck outputs. For automatic generation, set `SDL_COMPDB_PLATFORM`
(e.g. `wasm32`) and `SDL_COMPDB_MODE` (e.g. `debug`) in the editor environment.
Use the appropriate SDK shell for mobile targets.

### Build settings

Buck2 defaults to release mode. Pass `-c sample.mode=debug` for symbols and
unoptimized code, `-c sample.mode=size` for size optimization or
`-c sample.mode=sanitize` for native AddressSanitizer and UndefinedBehaviorSanitizer.
Build modes affect C and C++ compilation. Android packages remain debug-signed.

Disable optional codecs, native font extensions or SDL renderers with
`-c sample.disable=png,wav,harfbuzz,plutosvg,metal,vulkan`. Omit features you
want to keep. This changes compile definitions. Nix still provides the desktop
development libraries and the sample keeps its required SVG and Vorbis support.

The root `BUCK` declares one application. Select a platform directly or use a
convenience alias. For example, these commands build the web application and
its linked JavaScript and Wasm before assets are packaged.

```sh
buck2 build //:sdl-min --target-platforms //platforms:wasm32
buck2 build '//:sdl-min-web[linked]'
```

Other platform names are `windows-x86_64`, `android-arm64`, `ios-arm64`,
`ios-sim-arm64`, and the matching host label (`macos-arm64`, `linux-arm64` or
`linux-x86_64`). Cross targets expose `[linked]`. Android also exposes
`//:sdl-min-android[unsigned]` for the aligned APK before debug signing.

Nix builds a read-only Buck configuration with tool paths and archive
metadata. The shell's `buck2` wrapper supplies it through `--config-file`. Re-enter it after changing pins or the flake. Buck2
downloads the four SDL archives directly. The Nix package prefetches them
as fixed-output derivations so compilation can run offline.

Build libraries individually with `buck2 build //third_party:sdl3`,
`//third_party:sdl3_image`, `//third_party:sdl3_mixer` or
`//third_party:sdl3_ttf`. Buck2 compiles and archives each library.
Native and cross builds share the archive rules in `third_party/BUCK`.
Buck2 selects a platform and SDK, writes SDL's configuration header, and
compiles the sources listed in `third_party/profiles.bzl`. To inspect or build one
configured library, run

```sh
buck2 cquery 'deps(//:sdl-min-web)'
buck2 build --target-platforms //third_party:web //third_party:sdl3_archive
```

The `//third_party:sdk` toolchain reads Nix store locations from the Nix
configuration. Each cross application selects its platform through a configured alias.
The default shell supports desktop and web builds together, plus Windows on
Linux. With `--impure`, it also includes iOS when `SDL_XCODE_DEVELOPER_DIR`
is set and Android when you opt in to the SDK license as described below.
For example, on Apple Silicon you can build several targets in one invocation.

```sh
SDL_XCODE_DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  nix develop --impure -c buck2 build //:sdl-min //:sdl-min-web //:sdl-min-ios-sim
```

The add-ons use a reduced feature set for this sample, including SVG, PNG, Ogg Vorbis and TrueType.
The executable needs the three assets alongside it.

### Android ARM64

On x86_64 Linux or Apple Silicon macOS, Nix supplies JDK 17, Android SDK 35,
build tools 35 and NDK 28. Only run the following commands if you accept the
[Android SDK license](https://developer.android.com/studio/terms). The variable
applies to that invocation only.

```sh
mkdir -p build
NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE=1 nix build --impure .#android --out-link build/android-nix
NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE=1 nix develop --impure .#android -c adb install build/android-nix/sdl-min-debug.apk
```

To install and launch on a connected device, run
`NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE=1 nix develop --impure .#android -c buck2 run //:sdl-min-android`.
Use `-- --serial SERIAL` to select a device. The launcher signs the unsigned
APK with a reusable development key in `$XDG_DATA_HOME/sdl-min/debug.jks`
(default `~/.local/share/sdl-min/debug.jks`) and uses `adb install -r`.
It never automatically uninstalls an app.

For direct Buck2 builds, run
`NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE=1 nix develop --impure .#android -c buck2 build //:sdl-min-android --out build/android`.
The APK targets ARM64 devices running Android 8 (API 26) or later.
Each fresh packaging action generates a temporary debug key. Upgrading an
installation signed by a different key requires uninstalling the old app first,
which deletes its local data.

### iOS ARM64

Use Apple Silicon macOS with full Xcode installed. Nix supplies LLVM and imports
the iPhoneOS and iPhoneSimulator SDKs and compiler runtimes from Xcode into
the local store. This requires `--impure`. For a custom Xcode location, set
`SDL_XCODE_DEVELOPER_DIR` to its `Contents/Developer` directory.

```sh
mkdir -p build
nix build --impure .#ios-sim --out-link build/ios-sim
nix build --impure .#ios --out-link build/ios
```

To run on a booted iOS 15 or newer simulator with Xcode selected, use

```sh
xcrun simctl install booted build/ios-sim/sdl-min.app
xcrun simctl launch booted com.sarifb.sdlmin
```

The device bundle at `build/ios/sdl-min.app` needs developer signing and a
provisioning profile before installation. To build both bundles directly, run
`nix develop --impure .#ios -c buck2 build //:sdl-min-ios //:sdl-min-ios-sim --show-simple-output`.

### Windows x86_64 from Linux

On x86_64 Linux, cross-compile the Windows GUI application with the
pinned LLVM-MinGW toolchain. ARM64 Linux hosts can build the same target.

```sh
nix build .#windows --out-link result-windows
```

For incremental development from the repository root:

```sh
nix develop
buck2 build //:sdl-min-windows --out build/windows
```

Copy the contents of either output directory to Windows 10 or 11 x64.
Keep `Inter-VariableFont.ttf`, `gs_tiger.svg` and `the_entertainer.ogg`
beside `sdl-min.exe`, then double-click the executable. SDL, FreeType
and the C++ runtime are linked statically. Windows provides the system
DLLs and Universal CRT. The build does not require Visual Studio.

### WebAssembly

From the repository root, build a static site and serve it over HTTP.

```sh
nix build .#web --out-link result-web
nix develop -c python3 -m http.server 8000 --bind 127.0.0.1 --directory result-web
```

Open [localhost:8000](http://127.0.0.1:8000/) and click **Start sample**
to enable browser audio. Stop the server with Ctrl+C.

For incremental builds, use the Buck2 target inside `nix develop`.

```sh
buck2 build //:sdl-min-web --out build/site
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/site
```

Keep `index.html`, `assets.js`, `sample.js`, `sample.wasm` and `sample.data` together.
The data file contains the font, SVG and Ogg audio. A static host must
serve WebAssembly with the `application/wasm` MIME type.

The flake supplies Emscripten. Buck2 compiles the pinned SDL libraries
and FreeType for wasm32. The browser
build uses FreeType alone for the sample text and omits the native
HarfBuzz and PlutoSVG extensions. SDL_image handles the tiger SVG.

## Checking reproducibility

Run `tools/check-reproducible.sh` from a clean checkout with Nix. It builds
the desktop and web packages, then asks Nix to rebuild them offline and
compare the outputs. Pass package names to narrow or extend the check.
For example, on Linux use `tools/check-reproducible.sh coldeer windows`.
The same license requirements as the Android build apply to
`NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE=1 tools/check-reproducible.sh android-unsigned`.
The signed debug APK uses a fresh key and is excluded from comparisons.

## Updating SDL
Run the maintenance scripts in `nix develop`. By default they print a diff and
exit nonzero on drift. Review the diff before repeating a command with
`--write`.

```sh
python3 tools/update-profiles.py --pin SDL_image "$revision"
tools/check-profiles.sh
```

Set `revision` to a verified 40-character upstream commit. The pin command
downloads that archive and computes SHA-256, SHA-1 and byte count from the
same bytes. Re-enter the shell after writing a pin so Buck2 sees the change.
The profile check builds the pinned source targets, compares the add-ons'
CMake source lists, refreshes the Wayland protocol names and checks that
every selected SDL core file exists.

To refresh core selection, configure the pinned SDL source separately with
CMake and Ninja for the desired platform. Enable `SDL_STATIC` and
`CMAKE_EXPORT_COMPILE_COMMANDS`, disable `SDL_SHARED` and precompiled headers,
and use the target SDK and intended backends. Pass the directory containing
`compile_commands.json` and the generated configuration header. For example,

```sh
python3 tools/update-profiles.py --build macos build/sdl-probe
```

Supported profile names are `macos`, `linux` (ARM64 baseline), `windows`, `ios`,
`android`, `web` and `freetype`. The iOS simulator shares the device profile.
Use a separate FreeType compile database for `freetype`. The script retains
the portable FreeType system backend. It updates only the requested profiles
and groups shared entries in `third_party/profiles.bzl`.

Review nested pins, non-boolean definitions, framework and system library
flags separately in `third_party/rules.bzl` and `third_party/cross.py`.
Only this optional profile refresh requires CMake and Ninja.

## Coldeer packaging

Build and run the Coldeer package directly with Nix from the repository root.

```sh
nix build .#coldeer
./result/bin/sdl-min
```

Plain `nix build` selects the same package. Buck2 assembles the directory
with `//:sdl-min-pkg` and Nix installs it in the store. This avoids calling
the Nix daemon from inside the build sandbox.

Inside `nix develop`, the application and its three assets share one
package layout. The first command builds the directory locally. The
second imports it into the local Nix store through Coldeer's Rust CLI.

```sh
buck2 build //:sdl-min-pkg --show-output
path_file=$(buck2 build '//:sdl-min-pkg[store_path]' --show-simple-output)
package=$(cat "$path_file")
nix-store -q --references "$package"
"$package/bin/sdl-min"
```

The flake pins Coldeer and materializes its Buck2 sources under the ignored
`.coldeer/cell` directory. SDK and compiler settings stay in the Nix store. The C++
binary uses Coldeer's toolchain. SDL's archive rules expose Nix library
candidates so Coldeer can retain the runtime dependencies it finds.
The import requires access to the local Nix daemon.

To work on a sibling Coldeer checkout, enter this shell from the sample root:

```sh
nix develop --override-input coldeer "git+file://$(cd ../coldeer-repo && pwd)"
```

Re-enter the shell after editing Coldeer. The override uses its
`lib.mkBuck2Cell` export when available. The pinned release uses
`nix/legacy-coldeer.nix` until that export is published. For revisions
without `rules/application.bzl`, the flake supplies the compatibility copy
from `nix/application.bzl`. Remove it when updating the pin to a release
that contains the application rules.
