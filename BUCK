load("//third_party:cpp_tools.bzl", "cpp_format", "cpp_lint")
load("//third_party:compdb.bzl", "compilation_database")
load("@coldeer//rules:application.bzl", "application")
load("//third_party:cross.bzl", "cross_sample")
load("//third_party:sdk.bzl", "MODE", "mode_flags")

_DEPS = [
    "//third_party:sdl3_ttf",
    "//third_party:sdl3_image",
    "//third_party:sdl3_mixer",
    "//third_party:sdl3",
]

application(
    name = "sdl-min",
    srcs = ["src/main.cpp"],
    assets = glob(["src/*.ttf", "src/*.ogg", "src/*.svg"]),
    compiler_flags = ["-std=c++20"] + mode_flags(),
    linker_flags = ["-fsanitize=address,undefined"] if MODE == "sanitize" else [],
    deps = _DEPS,
    platforms = {
        "web": ("//third_party:target[web]", "//platforms:wasm32"),
        "windows": ("//third_party:target[windows]", "//platforms:windows-x86_64"),
        "android": ("//third_party:target[android]", "//platforms:android-arm64"),
        "ios": ("//third_party:target[ios]", "//platforms:ios-arm64"),
        "ios-sim": ("//third_party:target[ios-sim]", "//platforms:ios-sim-arm64"),
    },
    cross = cross_sample,
    shell = "web/index.html",
    android = ["mobile/apk.py", "mobile/AndroidManifest.xml", "mobile/MainActivity.java"],
)

compilation_database(
    name = "compdb",
    app = "sdl-min",
    deps = _DEPS,
    examples = ["//common:visibility", "//tests:rect", "//benchmarks:all"],
)

cpp_format(
    name = "fmt",
    srcs = glob(["src/**/*." + ext for ext in ["cc", "cpp", "cxx", "h", "hh", "hpp", "hxx"]]) + [
        "//common:header",
        "//common:implementation",
        "//tests:example",
        "//benchmarks:example",
    ],
)

cpp_lint(name = "lint", database = ":compdb")
