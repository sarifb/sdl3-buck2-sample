load(":compdb.bzl", "CompileInfo")
load(":rules.bzl", "Headers")
load("@coldeer//rules:application.bzl", "Sdk")
load(":sdk.bzl", "MODE")

def _cross(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    platform = sdk.platform
    env, flags = sdk.env, sdk.flags
    srcs = [dep[Headers].src for dep in ctx.attrs.libraries]
    output_name = {"ios": "sdl-min.app", "ios-sim": "sdl-min.app", "web": "site"}.get(platform, platform)
    package = ctx.actions.declare_output(output_name, dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = ctx.attrs.shell or "-"
    driver = ctx.attrs.driver
    packager = ctx.attrs.packager

    app = ctx.actions.declare_output("main.o")
    cmd = cmd_args(env["CXX"], flags, "-std=c++20", "-c", main)
    for src in srcs:
        cmd.add(cmd_args(src, format = "-I{}/include"))
    ctx.actions.run(cmd_args(cmd, "-o", app.as_output()), category = "cross_main", env = env)
    linked = ctx.actions.declare_output("linked", dir = True)
    libraries = [dep[DefaultInfo].default_outputs[0] for dep in ctx.attrs.libraries]
    ctx.actions.run(cmd_args("python3", driver, "link", MODE, linked.as_output(), app, libraries), category = "cross_link", env = env)
    stages = {"linked": [DefaultInfo(default_output = linked)]}
    if packager:
        unsigned = ctx.actions.declare_output("unsigned", dir = True)
        ctx.actions.run(cmd_args("python3", packager[0], "package", unsigned.as_output(), linked, ctx.attrs.sdl, packager[1:], assets), category = "apk_package", env = env)
        stages["unsigned"] = [DefaultInfo(default_output = unsigned)]
        ctx.actions.run(cmd_args("python3", packager[0], "sign", package.as_output(), unsigned), category = "apk_sign", env = env, local_only = True)
    else:
        ctx.actions.run(cmd_args("python3", driver, "package", package.as_output(), linked, shell, assets), category = "bundle", env = env)
    run = cmd_args("python3", ctx.attrs.launcher, platform)
    if packager:
        run.add(unsigned, packager[0])
    else:
        run.add(package)
    return [DefaultInfo(default_output = package, sub_targets = stages), RunInfo(args = run), CompileInfo(entries = [{"file": main, "arguments": cmd}])]

_target = rule(impl = _cross, attrs = {
    "libraries": attrs.list(attrs.dep(providers = [Headers])),
    "sdl": attrs.source(),
    "main": attrs.source(),
    "launcher": attrs.source(),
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
        launcher = "tools/launch.py",
        assets = assets,
        shell = select({"//third_party:target[web]": shell, "DEFAULT": None}),
        driver = "//third_party:cross.py",
        packager = select({"//third_party:target[android]": android, "DEFAULT": []}),
        libraries = [dep + "_archive" for dep in deps] + ["//third_party:freetype_archive"],
        sdl = "//third_party:SDL_src",
    )
