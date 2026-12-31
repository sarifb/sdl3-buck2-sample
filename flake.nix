{
  inputs.coldeer.url = "github:sarifb/coldeer/751cac7dcb626d436c09817eb9990399cfcd1c82";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  outputs =
    {
      self,
      nixpkgs,
      coldeer,
    }:
    let
      each = nixpkgs.lib.genAttrs [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
      androidEnabled =
        system: system != "aarch64-linux" && builtins.getEnv "NIXPKGS_ACCEPT_ANDROID_SDK_LICENSE" == "1";
      iosEnabled = system: system == "aarch64-darwin" && builtins ? currentSystem;
      setup =
        system:
        let
          p = nixpkgs.legacyPackages.${system};
          linux = p.stdenv.hostPlatform.isLinux;
          iosEnv = import ./nix/ios.nix { pkgs = p; };
          android = import ./nix/android.nix { inherit nixpkgs system; };
          upstream =
            if coldeer ? lib.mkBuck2Cell then
              coldeer.lib.mkBuck2Cell { pkgs = p; }
            else
              import ./nix/legacy-coldeer.nix { inherit p coldeer; };
          # Compatibility with the published Coldeer pin until it includes application.bzl.
          cell = upstream // {
            source =
              if builtins.pathExists (coldeer + "/rules/application.bzl") then
                upstream.source
              else
                p.runCommand "coldeer-compat" { } ''
                  cp -R ${upstream.source} "$out"
                  chmod u+w "$out/rules"
                  cp ${./nix/application.bzl} "$out/rules/application.bzl"
                '';
          };
          pins = builtins.filter (s: s != "") (
            p.lib.splitString "\n" (builtins.readFile ./third_party/deps.txt)
          );
          archives =
            cross:
            p.linkFarm "sdl-archives" (
              map
                (
                  line:
                  let
                    fields = p.lib.splitString " " line;
                    name = builtins.head fields + ".tar.gz";
                  in
                  {
                    inherit name;
                    path = p.fetchurl {
                      inherit name;
                      url = builtins.elemAt fields 1;
                      sha256 = builtins.elemAt fields 2;
                    };
                  }
                )
                (
                  builtins.filter (
                    line: p.lib.hasPrefix "SDL" line || (cross && p.lib.hasPrefix "freetype " line)
                  ) pins
                )
            );
          tools =
            with p;
            [
              buck2
              python3
              pkg-config
              gnutar
              gzip
              llvmPackages.clang
              llvmPackages.bintools
              coreutils
              nil
            ]
            ++ p.lib.optionals linux [ p.wayland-scanner ];
          libs =
            with p;
            [
              freetype
              harfbuzz
              plutosvg
              plutovg
            ]
            ++ lib.optionals linux [
              libx11
              libxcb
              libxext
              libxrandr
              libxrender
              libxcursor
              libxi
              libxscrnsaver
              libxfixes
              libxtst
              libGL
              libglvnd
              alsa-lib
              libpulseaudio
              libxkbcommon
              wayland
              wayland-protocols
            ];
          nativeLibs = target: p.lib.optionals (target == "pkg" || target == "shell") libs;
          config =
            target: withAndroid: withIos:
            p.runCommand "sdl-buckconfig"
              {
                nativeBuildInputs = tools;
                buildInputs = nativeLibs target;
              }
              ''
                unset SDL_IOS_SDK SDL_ANDROID_JAR
                ${p.lib.optionalString withAndroid android.env}
                ${p.lib.optionalString withIos iosEnv}
                export SDL_NATIVE=${if target == "pkg" || target == "shell" then "1" else "0"}
                export SDL_NATIVE_PATH=${p.lib.makeBinPath tools}
                export SDL_EMSCRIPTEN=${if target == "web" || target == "shell" then p.emscripten else ""}
                export SDL_MINGW=${
                  if linux && (target == "windows" || target == "shell") then
                    import ./nix/llvm-mingw.nix { pkgs = p; }
                  else
                    ""
                }
                export SDL_CROSS_PATH=${
                  p.lib.makeBinPath (
                    with p;
                    [
                      python3
                      coreutils
                      nodejs
                      bash
                      gnugrep
                      gnused
                      findutils
                      gawk
                      which
                      file
                      unzip
                    ]
                  )
                }
                export SDL_NIX_PATHS='${builtins.toJSON (map (lib: "${p.lib.getLib lib}") (nativeLibs target))}'
                export CC=${p.llvmPackages.clang}/bin/clang CXX=${p.llvmPackages.clang}/bin/clang++
                export AR=${p.llvmPackages.bintools}/bin/ar
                export SDL_CACHE=${if target == "shell" then "" else archives (target != "pkg")}
                python3 ${./third_party/environment.py} ${./third_party/deps.txt} ${cell.toolchain}/defs.bzl "$out"
              '';
          prepare = ''
            mkdir -p .coldeer/cell
            ${p.rsync}/bin/rsync -rc --delete ${cell.source}/ .coldeer/cell/
          '';
          shell =
            withAndroid: withIos:
            p.mkShell {
              packages =
                tools ++ [ p.llvmPackages.clang-tools ] ++ libs ++ p.lib.optionals withAndroid android.packages;
              shellHook =
                prepare
                + p.lib.optionalString withAndroid (
                  android.env
                  + ''
                    export PATH="$SDL_ANDROID_TOOLS:$ANDROID_HOME/platform-tools:$PATH"
                  ''
                )
                + ''
                  export PATH=${p.writeShellScriptBin "buck2" ''
                    config=${config "shell" withAndroid withIos}
                    real=${p.buck2}/bin/buck2
                    args=()
                    while (( $# )); do
                      arg=$1
                      args+=("$arg")
                      shift
                      case "$arg" in
                        --isolation-dir|--oncall|--config-file)
                          if (( $# )); then args+=("$1"); shift; fi ;;
                        audit)
                          if (( $# )); then
                            args+=("$1"); shift
                            exec "$real" "''${args[@]}" --config-file "$config" "$@"
                          fi ;;
                        build|run|test|install|targets|ctargets|uquery|query|cquery|aquery|bxl)
                          exec "$real" "''${args[@]}" --config-file "$config" "$@" ;;
                        -*) ;;
                        *) break ;;
                      esac
                    done
                    exec "$real" "''${args[@]}" "$@"
                  ''}/bin:$PATH
                '';
            };
          useAndroid = androidEnabled system;
          useIos = iosEnabled system && builtins.getEnv "SDL_XCODE_DEVELOPER_DIR" != "";
        in
        {
          shell = shell useAndroid useIos;
          windowsShell = (shell false false).overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ p.wine64 ];
          });
          iosShell = shell useAndroid true;
          androidShell = shell true useIos;
          package =
            target:
            let
              isAndroid = p.lib.hasPrefix "android" target;
              label = if target == "android-unsigned" then "android[unsigned]" else target;
            in
            p.stdenv.mkDerivation {
              name = if target == "pkg" then "sdl-min" else "sdl-min-${target}";
              dontStrip =
                isAndroid
                || builtins.elem target [
                  "windows"
                  "ios"
                  "ios-sim"
                ];
              src = self;
              nativeBuildInputs = tools ++ p.lib.optionals isAndroid android.packages;
              buildInputs = nativeLibs target;
              dontConfigure = true;
              buildPhase = ''
                export HOME="$TMPDIR"
                export SSL_CERT_FILE=${p.cacert}/etc/ssl/certs/ca-bundle.crt
                ${prepare}
                buck2 build --config-file ${
                  config target isAndroid (p.lib.hasPrefix "ios" target)
                } '//:sdl-min-${label}' --out app
                buck2 kill
              '';
              installPhase = ''
                mkdir -p "$out"
                cp -R app/. "$out/${p.lib.optionalString (p.lib.hasPrefix "ios" target) "sdl-min.app"}"
              '';
            };
        };
    in
    {
      devShells = each (
        system:
        {
          default = (setup system).shell;
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          windows = (setup system).windowsShell;
        }
        // nixpkgs.lib.optionalAttrs (androidEnabled system) {
          android = (setup system).androidShell;
        }
        // nixpkgs.lib.optionalAttrs (iosEnabled system) {
          ios = (setup system).iosShell;
        }
      );
      packages = each (
        system:
        {
          coldeer = (setup system).package "pkg";
          web = (setup system).package "web";
          default = self.packages.${system}.coldeer;
        }
        // nixpkgs.lib.optionalAttrs nixpkgs.legacyPackages.${system}.stdenv.hostPlatform.isLinux {
          windows = (setup system).package "windows";
        }
        // nixpkgs.lib.optionalAttrs (androidEnabled system) {
          android = (setup system).package "android";
          android-unsigned = (setup system).package "android-unsigned";
        }
        // nixpkgs.lib.optionalAttrs (iosEnabled system) {
          ios = (setup system).package "ios";
          ios-sim = (setup system).package "ios-sim";
        }
      );
    };
}
