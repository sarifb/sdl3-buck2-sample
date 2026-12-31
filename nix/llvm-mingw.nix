# The host archive supplies Clang, LLD, libc++ and the MinGW-w64 UCRT sysroot.
{ pkgs }:
let
  arch = pkgs.stdenv.hostPlatform.uname.processor;
  version = "20261215";
  hashes = {
    x86_64 = "7f4e94c4c3a22644d55d161c15c3c0cb4aae2373a83af87e460bb8c0af7058be";
    aarch64 = "8285046ceb5fb848bcdb8db2bdaef075725453b128ab339f8d4498140dd62eb5";
  };
in pkgs.stdenvNoCC.mkDerivation {
  pname = "llvm-mingw";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/mstorsjo/llvm-mingw/releases/download/${version}/llvm-mingw-${version}-ucrt-ubuntu-22.04-${arch}.tar.xz";
    sha256 = hashes.${arch};
  };
  nativeBuildInputs = [ pkgs.autoPatchelfHook ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib pkgs.zlib pkgs.zstd ];
  # The bundled debugger needs distribution-specific ncurses and libxml2 ABIs.
  # Only the compiler, linker and target sysroots are needed here.
  postUnpack = ''
    rm -f "$sourceRoot"/bin/*lldb* "$sourceRoot"/lib/liblldb*
  '';
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  installPhase = ''
    mkdir -p "$out"
    cp -a . "$out/"
  '';
}
