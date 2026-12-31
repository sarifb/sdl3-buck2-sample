"""Compile cross targets with SDKs supplied by their Nix development shells."""
_MOBILE = json.decode(read_config("sdl", "mobile"))
_MINGW = read_config("sdl", "mingw")
_EM = read_config("sdl", "emscripten")
_PATH = read_config("sdl", "cross_path")

def _cross(ctx):
    windows = ctx.attrs.platform == "windows"
    if windows and not _MINGW:
        fail("The Windows cross-compiler requires a Linux host. Enter nix develop on Linux.")
    prefix = "x86_64-w64-mingw32-" if windows else "em"
    cc = prefix + ("clang" if windows else "cc")
    cxx = prefix + ("clang++" if windows else "++")
    env = {"PATH": (_MINGW if windows else _EM) + "/bin:" + _PATH}
    platform = ctx.attrs.platform
    flags = []
    if platform in ["ios", "ios-sim", "android"]:
        if platform not in _MOBILE:
            fail("Use nix develop --impure .#android or .#ios for mobile targets")
        env = dict(_MOBILE[platform])
        env["MOBILE"] = platform
        cc, cxx = env["CC"], env["CXX"]
        if platform == "android":
            env["PATH"] = env["JAVA_HOME"] + "/bin:" + env["BUILD_TOOLS"] + ":" + _PATH + ":/usr/bin:/bin"
            flags = ["-fPIC"]
        else:
            env["PATH"] = env["LLVM"] + ":" + _PATH + ":/usr/bin:/bin"
            env["TRIPLE"] = "arm64-apple-ios15.0" + ("-simulator" if platform == "ios-sim" else "")
            flags = ["-target", env["TRIPLE"], "-isysroot", env["SDKROOT"]]
    elif windows:
        env.update({"CC": cc, "CXX": cxx, "RC": prefix + "windres"})
    else:
        env.update({"EM_CACHE": _EM + "/share/emscripten/cache", "EMCC_CORES": "2"})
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
    "platform": attrs.enum(["web", "windows", "android", "ios", "ios-sim"]),
    "driver": attrs.source(),
    "packager": attrs.list(attrs.source()),
})

def cross_sample(name, platform, shell = None):
    _target(
        name = name,
        platform = platform,
        main = "src/main.cpp",
        assets = ["src/gs_tiger.svg", "src/the_entertainer.ogg", "src/Inter-VariableFont.ttf"],
        shell = shell,
        driver = "//third_party:cross.py",
        packager = ["mobile/apk.py", "mobile/AndroidManifest.xml", "mobile/MainActivity.java"] if platform == "android" else [],
        sources = ["//third_party:" + dep + "_src" for dep in ["SDL", "SDL_image", "SDL_mixer", "SDL_ttf", "freetype"]],
    )
