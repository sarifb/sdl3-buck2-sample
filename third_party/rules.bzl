_ENV = json.decode(read_config("sdl", "env"))
_CACHE = read_config("sdl", "cache")

def _archive(ctx):
    out = ctx.actions.declare_output("sources", dir = True)
    cache = _CACHE
    if cache:
        tar = cache + "/" + ctx.attrs.project + ".tar.gz"
    else:
        tar = ctx.actions.download_file("source.tar.gz", ctx.attrs.url, sha256 = ctx.attrs.sha, sha1 = ctx.attrs.sha1, size_bytes = ctx.attrs.size)
    ctx.actions.run(cmd_args("python3", ctx.attrs.script, "extract", tar, ctx.attrs.sha, out.as_output()), env = _ENV, category = "extract")
    return [DefaultInfo(default_output = out)]

archive = rule(impl = _archive, attrs = {
    "project": attrs.string(), "sha": attrs.string(), "sha1": attrs.string(), "size": attrs.int(), "url": attrs.string(),
    "script": attrs.source(default = "//third_party:driver.py"),
})

Headers = provider(fields = ["root", "link"])

def _library(ctx):
    env = _ENV
    src = ctx.attrs.src
    core = ctx.attrs.core
    flags = ctx.attrs.flags
    cfg = ctx.actions.declare_output("config", dir = True)
    manifest = ctx.actions.declare_output("units.json")
    link = ctx.actions.declare_output("link.json")
    ctx.actions.run(cmd_args("python3", ctx.attrs.script, "configure", src, cfg.as_output(), manifest.as_output(), link.as_output()), env = env, category = "configure")
    lib = ctx.actions.declare_output("lib" + ctx.label.name + ".a")

    def compile_units(ctx, artifacts, outputs):
        objects = []
        for i, unit in enumerate(artifacts[manifest].read_json()):
            obj = ctx.actions.declare_output(str(i) + ".o")
            args = cmd_args(env["CC"], "-O2", flags, unit, "-o", obj.as_output(), hidden = [src, cfg])
            if core:
                args.add(cmd_args(core, format = "-I{}/include"))
            ctx.actions.run(args, category = "compile", identifier = str(i), env = env)
            objects.append(obj)
        ctx.actions.run(cmd_args(env["AR"], "rcs", outputs[lib].as_output(), objects), env = env, category = "archive")

    ctx.actions.dynamic_output(dynamic = [manifest], inputs = [], outputs = [lib.as_output()], f = compile_units)
    return [DefaultInfo(default_output = lib), Headers(root = src, link = link)]

library = rule(impl = _library, attrs = {
    "src": attrs.source(), "core": attrs.option(attrs.source(), default = None), "flags": attrs.list(attrs.string()),
    "script": attrs.source(default = "//third_party:driver.py"),
})

def _sample(ctx):
    env = _ENV
    exe = ctx.actions.declare_output("bin/sdl-min")
    cmd = cmd_args("python3", ctx.attrs.script, "link", exe.as_output(), ctx.attrs.main)
    for dep in ctx.attrs.libs:
        cmd.add(dep[Headers].root, dep[Headers].link, dep[DefaultInfo].default_outputs)
    ctx.actions.run(cmd, env = env, category = "link")
    files = {a.basename: a for a in ctx.attrs.assets}
    files["sdl-min"] = exe
    bundle = ctx.actions.copied_dir("app", files)
    return [DefaultInfo(default_output = bundle), RunInfo(args = cmd_args(bundle, format = "{}/sdl-min"))]

sample = rule(impl = _sample, attrs = {
    "main": attrs.source(), "assets": attrs.list(attrs.source()), "libs": attrs.list(attrs.dep()),
    "script": attrs.source(default = "//third_party:driver.py"),
})
def sdl_library(name, project, flags = []):
    url, sha, sha1, size = json.decode(read_config("sdl", "pins"))[project]
    archive(name = project + "_src", url = url, sha = sha, sha1 = sha1, size = size, project = project)
    library(
        name = name,
        src = ":" + project + "_src",
        core = None if project == "SDL" else ":SDL_src",
        flags = flags,
        visibility = ["PUBLIC"],
    )

def _source(ctx):
    return [DefaultInfo(default_output = ctx.attrs.src)]

source = rule(impl = _source, attrs = {"src": attrs.source()})
