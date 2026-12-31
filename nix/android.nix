{ nixpkgs, system }:
let
  pkgs = import nixpkgs { inherit system; config.allowUnfree = true; };
  platform = "35";
  buildTools = "35.0.0";
  ndk = "28.2.13676358";
  sdk = (pkgs.androidenv.composeAndroidPackages {
    platformVersions = [ platform ];
    buildToolsVersions = [ buildTools ];
    includeCmake = false;
    includeNDK = true;
    ndkVersion = ndk;
  }).androidsdk;
  root = "${sdk}/libexec/android-sdk";
in {
  packages = [ sdk pkgs.jdk17 ];
  env = ''
    export ANDROID_HOME=${root}
    export ANDROID_NDK_HOME=${root}/ndk-bundle
    export SDL_ANDROID_JAR=${root}/platforms/android-${platform}/android.jar
    export SDL_ANDROID_TOOLS=${root}/build-tools/${buildTools}
    export JAVA_HOME=${pkgs.jdk17}
  '';
}
