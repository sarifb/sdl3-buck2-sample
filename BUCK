load("//third_party:web.bzl", "web")
load("@coldeer//rules:defs.bzl", "coldeer_package")
load("@prelude//:rules.bzl", "cxx_binary")
load("//third_party:rules.bzl", "sample")

cxx_binary(
    name = "sdl-min-bin",
    executable_name = "sdl-min",
    srcs = ["src/main.cpp"],
    compiler_flags = ["-std=c++20", "-O2"],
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

web(
    name = "sdl-min-web",
    main = "src/main.cpp",
    assets = ["src/gs_tiger.svg", "src/the_entertainer.ogg", "src/Inter-VariableFont.ttf"],
    shell = "web/index.html",
    driver = "web/build.py",
    sources = ["//third_party:" + dep + "_src" for dep in ["SDL", "SDL_image", "SDL_mixer", "SDL_ttf", "freetype"]],
)
