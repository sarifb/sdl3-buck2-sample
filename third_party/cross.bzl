load("@prelude//:rules.bzl", "configured_alias")
load(":sdk.bzl", "Sdk")

def _cross(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    platform = sdk.platform
    env, flags = sdk.env, sdk.flags
    cc, cxx = env["CC"], env["CXX"]
    srcs = ctx.attrs.sources
    cfg = ctx.actions.declare_output("config", dir = True)
    manifest = ctx.actions.declare_output("units.json")
    ctx.actions.run(cmd_args("python3", ctx.attrs.driver, "configure", cfg.as_output(), manifest.as_output(), srcs), env = env, category = "cross_configure")
    output_name = {"ios": "sdl-min.app", "ios-sim": "sdl-min.app", "web": "site"}.get(platform, platform)
    package = ctx.actions.declare_output(output_name, dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = srcs[0] if platform == "android" else (ctx.attrs.shell or "-")
    driver = ctx.attrs.driver
    packager = ctx.attrs.packager

    def build(ctx, artifacts, outputs):
        objects = []
        for i, args in enumerate(artifacts[manifest].read_json()):
            obj = ctx.actions.declare_output(str(i) + ".o")
            cmd = cmd_args(cc, args, flags, "-O2", "-o", obj.as_output(), hidden = [srcs, cfg])
            ctx.actions.run(cmd, category = "cross_compile", identifier = str(i), env = env)
            objects.append(obj)
        app = ctx.actions.declare_output("main.o")
        cmd = cmd_args(cxx, flags, "-std=c++20", "-O2", "-c", main, "-o", app.as_output())
        for src in srcs:
            cmd.add(cmd_args(src, format = "-I{}/include"))
        ctx.actions.run(cmd, category = "cross_main", env = env)
        output = outputs[package].as_output()
        if packager:
            command = cmd_args("python3", packager[0], output, shell, packager[1:])
        else:
            command = cmd_args("python3", driver, "link", output, shell)
        ctx.actions.run(cmd_args(command, assets, "--", app, objects), category = "cross_link", env = env, local_only = bool(packager))

    ctx.actions.dynamic_output(dynamic = [manifest], inputs = [], outputs = [package.as_output()], f = build)
    return [DefaultInfo(default_output = package)]

_target = rule(impl = _cross, attrs = {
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
        sources = ["//third_party:" + dep + "_src" for dep in ["SDL", "SDL_image", "SDL_mixer", "SDL_ttf", "freetype"]],
    )
