# Compatibility for the published revision before lib.mkBuck2Cell.
{ p, coldeer }:
let rust = coldeer.inputs.nixpkgs.legacyPackages.${p.stdenv.hostPlatform.system};
in {
  source = p.runCommand "coldeer-cell" {} ''
    mkdir "$out"
    cp -R ${coldeer}/{BUCK,flake.lock,src,nix,constraints,rules,toolchains} "$out/"
  '';
  toolchain = p.writeTextDir "defs.bzl" ''
    CC = "${p.llvmPackages.clang}/bin/clang"
    CXX = "${p.llvmPackages.clang}/bin/clang++"
    AR = "${p.llvmPackages.llvm}/bin/llvm-ar"
    LLD = "${p.llvmPackages.lld}/bin/ld.lld"
    PYTHON = "${p.python3}/bin/python3"
    RUSTC = "${rust.rustc}/bin/rustc"
    RUSTDOC = "${rust.rustc}/bin/rustdoc"
    CLIPPY = "${rust.clippy}/bin/clippy-driver"
    RUST_NIX_PATHS = ["${rust.rustc}"]
    CXX_NIX_PATHS = ${builtins.toJSON (map toString [ p.llvmPackages.clang p.llvmPackages.llvm p.stdenv.cc.libc ])}
    CXX_RUNTIME_LINK_FLAGS = ${builtins.toJSON (p.lib.optionals p.stdenv.hostPlatform.isLinux [ "-Wl,-rpath,${p.stdenv.cc.cc.lib}/lib" ])}
  '';
}
