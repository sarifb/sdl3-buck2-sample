{
  inputs.coldeer.url = "github:sarifb/coldeer/751cac7dcb626d436c09817eb9990399cfcd1c82";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  outputs = { self, nixpkgs, coldeer }:
    let
      each = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" "aarch64-linux" ];
      setup = system:
        let
          p = nixpkgs.legacyPackages.${system};
          linux = p.stdenv.hostPlatform.isLinux;
          cell = if coldeer ? lib.mkBuck2Cell
            then coldeer.lib.mkBuck2Cell { pkgs = p; }
            else import ./nix/legacy-coldeer.nix { inherit p coldeer; };
          pins = builtins.filter (s: s != "") (p.lib.splitString "\n" (builtins.readFile ./third_party/deps.txt));
          archives = web: p.linkFarm "sdl-archives" (map (line:
            let fields = p.lib.splitString " " line;
                name = builtins.head fields + ".tar.gz";
            in {
              inherit name;
              path = p.fetchurl {
                inherit name;
                url = builtins.elemAt fields 1;
                sha256 = builtins.elemAt fields 2;
              };
            }) (builtins.filter (line: p.lib.hasPrefix "SDL" line || (web && p.lib.hasPrefix "freetype " line)) pins));
          tools = with p; [ buck2 cmake ninja python3 pkg-config gnutar gzip llvmPackages.clang llvmPackages.bintools coreutils ] ++ p.lib.optionals linux [ p.wayland-scanner ];
          libs = with p; [ freetype harfbuzz plutosvg plutovg ] ++ lib.optionals linux [
            libx11 libxcb libxext libxrandr libxrender libxcursor libxi libxscrnsaver libxfixes libxtst
            libGL libglvnd alsa-lib libpulseaudio libxkbcommon wayland wayland-protocols
          ];
          env = web: ''
            mkdir -p .coldeer/cell .coldeer/generated
            ${p.rsync}/bin/rsync -rc --delete ${cell.source}/ .coldeer/cell/
            cp -f ${cell.toolchain}/defs.bzl .coldeer/generated/
            export SDL_EMSCRIPTEN=${if web then p.emscripten else ""}
            export SDL_WEB_PATH=${p.lib.makeBinPath (with p; [ python3 cmake ninja coreutils nodejs bash gnugrep gnused ])}
            export CMAKE_PREFIX_PATH=${p.lib.optionalString linux (p.lib.concatMapStringsSep ":" (lib: "${p.lib.getDev lib}:${p.lib.getLib lib}") libs)}
            export SDL_NIX_PATHS='${builtins.toJSON (map (lib: "${p.lib.getLib lib}") libs)}'
            export CC=${p.llvmPackages.clang}/bin/clang CXX=${p.llvmPackages.clang}/bin/clang++
            export AR=${p.llvmPackages.bintools}/bin/ar
            export PATH=${p.lib.makeBinPath tools}:$PATH
            python3 third_party/environment.py
          '';
        in {
          shell = p.mkShell { packages = tools ++ libs; shellHook = env true; };
          package = web: p.stdenv.mkDerivation {
            name = if web then "sdl-min-web" else "sdl-min";
            src = self;
            nativeBuildInputs = tools;
            buildInputs = libs;
            dontConfigure = true;
            buildPhase = ''
              export HOME="$TMPDIR" SDL_CACHE=${archives web}
              export SSL_CERT_FILE=${p.cacert}/etc/ssl/certs/ca-bundle.crt
              ${env web}
              buck2 build //:${if web then "sdl-min-web" else "sdl-min-pkg"} --out app
              buck2 kill
            '';
            installPhase = ''
              mkdir -p "$out"
              cp -R app/. "$out/"
            '';
          };
        };
    in {
      devShells = each (system: { default = (setup system).shell; });
      packages = each (system: {
        coldeer = (setup system).package false;
        web = (setup system).package true;
        default = self.packages.${system}.coldeer;
      });
    };
}
