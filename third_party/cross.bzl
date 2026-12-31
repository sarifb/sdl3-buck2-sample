load(":rules.bzl", "Headers")
load(":sdk.bzl", "MODE", "Sdk")

def _cross(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    platform = sdk.platform
    env, flags = sdk.env, sdk.flags
    srcs = [dep[Headers].src for dep in ctx.attrs.libraries]
    output_name = {"ios": "sdl-min.app", "ios-sim": "sdl-min.app", "web": "site"}.get(platform, platform)
    package = ctx.actions.declare_output(output_name, dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = ctx.attrs.sdl if platform == "android" else (ctx.attrs.shell or "-")
    driver = ctx.attrs.driver
    packager = ctx.attrs.packager

    app = ctx.actions.declare_output("main.o")
    cmd = cmd_args(env["CXX"], flags, "-std=c++20", "-c", main, "-o", app.as_output())
    for src in srcs:
        cmd.add(cmd_args(src, format = "-I{}/include"))
    ctx.actions.run(cmd, category = "cross_main", env = env)
    if packager:
        command = cmd_args("python3", packager[0], package.as_output(), shell, packager[1:])
    else:
        command = cmd_args("python3", driver, MODE, package.as_output(), shell)
    ctx.actions.run(cmd_args(command, assets, "--", app, [dep[DefaultInfo].default_outputs[0] for dep in ctx.attrs.libraries]), category = "cross_link", env = env, local_only = bool(packager))
    return [DefaultInfo(default_output = package)]

_target = rule(impl = _cross, attrs = {
    "libraries": attrs.list(attrs.dep(providers = [Headers])),
    "sdl": attrs.source(),
    "main": attrs.source(),
    "assets": attrs.list(attrs.source()),
    "shell": attrs.option(attrs.source(), default = None),
    "sdk": attrs.toolchain_dep(default = "//third_party:sdk"),
    "driver": attrs.source(),
    "packager": attrs.list(attrs.source()),
})

def cross_sample(name, srcs, deps, assets, shell, android):
    if len(srcs) != 1:
        fail("The SDL sample requires one main source")
    _target(
        name = name,
        main = srcs[0],
        assets = assets,
        shell = select({"//third_party:target[web]": shell, "DEFAULT": None}),
        driver = "//third_party:cross.py",
        packager = select({"//third_party:target[android]": android, "DEFAULT": []}),
        libraries = [dep + "_archive" for dep in deps] + ["//third_party:freetype_archive"],
        sdl = "//third_party:SDL_src",
    )
