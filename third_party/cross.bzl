"""Build the SDL sample with Emscripten or LLVM-MinGW."""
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
    if windows:
        env.update({"CC": cc, "CXX": cxx, "RC": prefix + "windres"})
    else:
        env.update({"EM_CACHE": _EM + "/share/emscripten/cache", "EMCC_CORES": "2"})
    srcs = ctx.attrs.sources
    cfg = ctx.actions.declare_output("config", dir = True)
    manifest = ctx.actions.declare_output("units.json")
    ctx.actions.run(cmd_args("python3", ctx.attrs.driver, "configure", cfg.as_output(), manifest.as_output(), srcs), env = env, category = "cross_configure")
    package = ctx.actions.declare_output("windows" if windows else "site", dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = ctx.attrs.shell or "-"
    driver = ctx.attrs.driver

    def build(ctx, artifacts, outputs):
        objects = []
        for i, args in enumerate(artifacts[manifest].read_json()):
            obj = ctx.actions.declare_output(str(i) + ".o")
            cmd = cmd_args(cc, args, "-O2", "-o", obj.as_output(), hidden = [srcs, cfg])
            ctx.actions.run(cmd, category = "cross_compile", identifier = str(i), env = env)
            objects.append(obj)
        app = ctx.actions.declare_output("main.o")
        cmd = cmd_args(cxx, "-std=c++20", "-O2", "-c", main, "-o", app.as_output())
        for src in srcs:
            cmd.add(cmd_args(src, format = "-I{}/include"))
        ctx.actions.run(cmd, category = "cross_main", env = env)
        ctx.actions.run(cmd_args("python3", driver, "link", outputs[package].as_output(), shell, assets, "--", app, objects), category = "cross_link", env = env)

    ctx.actions.dynamic_output(dynamic = [manifest], inputs = [], outputs = [package.as_output()], f = build)
    return [DefaultInfo(default_output = package)]

_target = rule(impl = _cross, attrs = {
    "sources": attrs.list(attrs.source()),
    "main": attrs.source(),
    "assets": attrs.list(attrs.source()),
    "shell": attrs.option(attrs.source(), default = None),
    "platform": attrs.enum(["web", "windows"]),
    "driver": attrs.source(),
})

def cross_sample(name, platform, shell = None):
    _target(
        name = name,
        platform = platform,
        main = "src/main.cpp",
        assets = ["src/gs_tiger.svg", "src/the_entertainer.ogg", "src/Inter-VariableFont.ttf"],
        shell = shell,
        driver = "//third_party:cross.py",
        sources = ["//third_party:" + dep + "_src" for dep in ["SDL", "SDL_image", "SDL_mixer", "SDL_ttf", "freetype"]],
    )
