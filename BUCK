load("//third_party:sdk.bzl", "MODE", "mode_flags")
load("//third_party:cross.bzl", "cross_sample")
load("@coldeer//rules:defs.bzl", "coldeer_package")
load("@prelude//:rules.bzl", "cxx_binary")
load("//third_party:rules.bzl", "sample")

cxx_binary(
    name = "sdl-min-bin",
    executable_name = "sdl-min",
    srcs = ["src/main.cpp"],
    compiler_flags = ["-std=c++20"] + mode_flags(),
    linker_flags = ["-fsanitize=address,undefined"] if MODE == "sanitize" else [],
    deps = [
        "//third_party:sdl3_ttf",
        "//third_party:sdl3_image",
        "//third_party:sdl3_mixer",
        "//third_party:sdl3",
    ],
)

coldeer_package(
    name = "sdl-min-pkg",
    binaries = [":sdl-min-bin"],
    extra_files = {
        "bin/gs_tiger.svg": "src/gs_tiger.svg",
        "bin/the_entertainer.ogg": "src/the_entertainer.ogg",
        "bin/Inter-VariableFont.ttf": "src/Inter-VariableFont.ttf",
    },
)

sample(name = "sdl-min", package = ":sdl-min-pkg")

cross_sample(name = "sdl-min-web", platform = "web", shell = "web/index.html")
cross_sample(name = "sdl-min-windows", platform = "windows")
cross_sample(name = "sdl-min-ios", platform = "ios")
cross_sample(name = "sdl-min-ios-sim", platform = "ios-sim")
cross_sample(name = "sdl-min-android", platform = "android")
