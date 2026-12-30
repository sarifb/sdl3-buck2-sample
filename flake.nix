{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  outputs = { self, nixpkgs }:
    let
      each = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ];
      setup = system:
        let
          p = nixpkgs.legacyPackages.${system};
          linux = p.stdenv.hostPlatform.isLinux;
          pins = builtins.filter (s: s != "") (p.lib.splitString "\n" (builtins.readFile ./third_party/deps.txt));
          archives = p.linkFarm "sdl-archives" (map (line:
            let fields = p.lib.splitString " " line;
                name = builtins.head fields + ".tar.gz";
            in {
              inherit name;
              path = p.fetchurl {
                inherit name;
                url = builtins.elemAt fields 1;
                sha256 = builtins.elemAt fields 2;
              };
            }) (builtins.filter (p.lib.hasPrefix "SDL") pins));
          tools = with p; [ buck2 cmake ninja python3 pkg-config gnutar gzip llvmPackages.clang llvmPackages.bintools coreutils ] ++ p.lib.optionals linux [ p.wayland-scanner ];
          libs = with p; [ freetype harfbuzz plutosvg plutovg ] ++ lib.optionals linux [
            libx11 libxext libxrandr libxcursor libxi libxscrnsaver libxfixes
            libGL alsa-lib libpulseaudio libxkbcommon wayland wayland-protocols
          ];
          env = ''
            export CC=${p.llvmPackages.clang}/bin/clang CXX=${p.llvmPackages.clang}/bin/clang++
            export AR=${p.llvmPackages.bintools}/bin/ar
            export PATH=${p.lib.makeBinPath tools}:$PATH
            python3 third_party/environment.py
          '';
        in {
          shell = p.mkShell { packages = tools ++ libs; shellHook = env; };
          package = p.stdenv.mkDerivation {
            name = "sdl-min";
            src = self;
            nativeBuildInputs = tools;
            buildInputs = libs;
            dontConfigure = true;
            buildPhase = ''
              export HOME="$TMPDIR" SDL_CACHE=${archives}
              export SSL_CERT_FILE=${p.cacert}/etc/ssl/certs/ca-bundle.crt
              ${env}
              buck2 build //:sdl-min --out app
              buck2 kill
            '';
            installPhase = ''
              mkdir -p "$out/bin"
              cp -R app/. "$out/bin/"
            '';
          };
        };
    in {
      devShells = each (system: { default = (setup system).shell; });
      packages = each (system: { default = (setup system).package; });
    };
}
