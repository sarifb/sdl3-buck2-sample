load("//third_party:rules.bzl", "sample")

sample(
    name = "sdl-min",
    main = "src/main.cpp",
    assets = ["src/gs_tiger.svg", "src/the_entertainer.ogg", "src/Inter-VariableFont.ttf"],
    libs = ["//third_party:sdl3_" + x for x in ["ttf", "image", "mixer"]] + ["//third_party:sdl3"],
)
