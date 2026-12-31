# Apple supplies these two SDKs with Xcode. Import the SDKs and runtime archives
# into the store so the build actions never need a mutable Xcode path.
{ pkgs }:
let
  developer = builtins.getEnv "SDL_XCODE_DEVELOPER_DIR";
  root = if developer == "" then "/Applications/Xcode.app/Contents/Developer" else developer;
  sdk = platform:
    let path = root + "/Platforms/${platform}.platform/Developer/SDKs";
    in if builtins.pathExists path then
      "${builtins.path { inherit path; name = platform + "-sdks"; }}/${platform}.sdk"
    else throw "Run with --impure and point SDL_XCODE_DEVELOPER_DIR at Xcode.app/Contents/Developer";
  clangDir = root + "/Toolchains/XcodeDefault.xctoolchain/usr/lib/clang";
  versions = pkgs.lib.sort pkgs.lib.versionOlder
    (builtins.filter (v: builtins.match "[0-9]+(\\.[0-9]+)*" v != null)
      (builtins.attrNames (builtins.readDir clangDir)));
  runtime = platform: builtins.path {
    path = clangDir + "/${pkgs.lib.last versions}/lib/darwin/libclang_rt.${platform}.a";
    name = "libclang_rt.${platform}.a";
  };
  llvm = pkgs.llvmPackages;
in ''
  export SDL_IOS_SDK=${sdk "iPhoneOS"}
  export SDL_SIM_SDK=${sdk "iPhoneSimulator"}
  export SDL_IOS_RT=${runtime "ios"}
  export SDL_SIM_RT=${runtime "iossim"}
  export SDL_IOS_BIN=${llvm.clang-unwrapped}/bin
  export SDL_IOS_LLVM=${llvm.llvm}/bin
  export SDL_IOS_LD=${llvm.lld}/bin/ld64.lld
''
