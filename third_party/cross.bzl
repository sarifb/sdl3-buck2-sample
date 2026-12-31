load("@prelude//:rules.bzl", "configured_alias")
load(":sdk.bzl", "Sdk")

def _cross(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    platform = sdk.platform
    env, flags = sdk.env, sdk.flags
    srcs = ctx.attrs.sources
    output_name = {"ios": "sdl-min.app", "ios-sim": "sdl-min.app", "web": "site"}.get(platform, platform)
    package = ctx.actions.declare_output(output_name, dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = srcs[0] if platform == "android" else (ctx.attrs.shell or "-")
    driver = ctx.attrs.driver
    packager = ctx.attrs.packager

    app = ctx.actions.declare_output("main.o")
    cmd = cmd_args(env["CXX"], flags, "-std=c++20", "-O2", "-c", main, "-o", app.as_output())
    for src in srcs:
        cmd.add(cmd_args(src, format = "-I{}/include"))
    ctx.actions.run(cmd, category = "cross_main", env = env)
    if packager:
        command = cmd_args("python3", packager[0], package.as_output(), shell, packager[1:])
    else:
        command = cmd_args("python3", driver, "link", package.as_output(), shell)
    ctx.actions.run(cmd_args(command, assets, "--", app, ctx.attrs.libraries), category = "cross_link", env = env, local_only = bool(packager))
    return [DefaultInfo(default_output = package)]

_target = rule(impl = _cross, attrs = {
    "libraries": attrs.list(attrs.source()),
    "sources": attrs.list(attrs.source()),
    "main": attrs.source(),
    "assets": attrs.list(attrs.source()),
    "shell": attrs.option(attrs.source(), default = None),
    "sdk": attrs.toolchain_dep(default = "//third_party:sdk"),
    "driver": attrs.source(),
    "packager": attrs.list(attrs.source()),
})

def cross_sample(name, platform, shell = None):
    configured_alias(name = name, actual = ":" + name + "-app", configured_actual = (":" + name + "-app", "//third_party:" + platform))
    _target(
        name = name + "-app",
        main = "src/main.cpp",
        assets = ["src/gs_tiger.svg", "src/the_entertainer.ogg", "src/Inter-VariableFont.ttf"],
        shell = shell,
        driver = "//third_party:cross.py",
        packager = ["mobile/apk.py", "mobile/AndroidManifest.xml", "mobile/MainActivity.java"] if platform == "android" else [],
        libraries = ["//third_party:" + dep + "_archive" for dep in ["sdl3_image", "sdl3_mixer", "sdl3_ttf", "freetype", "sdl3"]],
        sources = ["//third_party:" + dep + "_src" for dep in ["SDL", "SDL_image", "SDL_mixer", "SDL_ttf"]],
    )
