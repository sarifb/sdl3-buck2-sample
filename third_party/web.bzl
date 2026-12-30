_EM = read_config("sdl", "emscripten")
_PATH = read_config("sdl", "web_path")
"""Compile each WebAssembly translation unit with Buck2 and link a static site."""

def _web(ctx):
    em = _EM
    env = {
        "PATH": em + "/bin:" + _PATH,
        "EM_CACHE": em + "/share/emscripten/cache",
        "EMCC_CORES": "2",
    }
    srcs = ctx.attrs.sources
    cfg = ctx.actions.declare_output("config", dir = True)
    manifest = ctx.actions.declare_output("units.json")
    ctx.actions.run(cmd_args("python3", ctx.attrs.driver, "configure", cfg.as_output(), manifest.as_output(), srcs), env = env, category = "web_configure")
    site = ctx.actions.declare_output("site", dir = True)
    main = ctx.attrs.main
    assets = ctx.attrs.assets
    shell = ctx.attrs.shell
    driver = ctx.attrs.driver

    def build(ctx, artifacts, outputs):
        objects = []
        for i, args in enumerate(artifacts[manifest].read_json()):
            obj = ctx.actions.declare_output(str(i) + ".o")
            cmd = cmd_args("emcc", args, "-O2", "-o", obj.as_output(), hidden = [srcs, cfg])
            ctx.actions.run(cmd, category = "web_compile", identifier = str(i), env = env)
            objects.append(obj)
        app = ctx.actions.declare_output("main.o")
        cmd = cmd_args("em++", "-std=c++20", "-O2", "-c", main, "-o", app.as_output())
        for src in srcs:
            cmd.add(cmd_args(src, format = "-I{}/include"))
        ctx.actions.run(cmd, category = "web_main", env = env)
        ctx.actions.run(cmd_args("python3", driver, "link", outputs[site].as_output(), shell, assets, "--", app, objects), category = "web_link", env = env)

    ctx.actions.dynamic_output(dynamic = [manifest], inputs = [], outputs = [site.as_output()], f = build)
    return [DefaultInfo(default_output = site)]

web = rule(impl = _web, attrs = {
    "sources": attrs.list(attrs.source()),
    "main": attrs.source(),
    "assets": attrs.list(attrs.source()),
    "shell": attrs.source(),
    "driver": attrs.source(),
})
