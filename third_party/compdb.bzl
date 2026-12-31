"""Collect real Buck argument lists without compiling or linking the application."""
load("@coldeer//rules:application.bzl", "Sdk")

CompileInfo = provider(fields = ["entries"])

def _compdb(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    entries = []
    for dep in ctx.attrs.units:
        entries.extend(dep[CompileInfo].entries)
    data = ctx.actions.write_json("commands.json", {
        "commands": entries,
        "env": sdk.env,
        "flags": sdk.flags,
    }, with_inputs = True)
    args = cmd_args("python3", ctx.attrs.writer, data)
    if ctx.attrs.native:
        args.add(ctx.attrs.native)
    return [DefaultInfo(), RunInfo(args = args)]

_database = rule(impl = _compdb, attrs = {
    "sdk": attrs.toolchain_dep(default = "//third_party:sdk"),
    "units": attrs.list(attrs.dep(providers = [CompileInfo])),
    "writer": attrs.source(),
    "native": attrs.list(attrs.source()),
})

def compilation_database(name, app, deps, examples = []):
    _database(
        name = name,
        writer = "tools/compdb.py",
        native = select({
            "//third_party:target[native]": [
                target + "[compilation-database]" for target in [":" + app + "-bin"] + examples
            ],
            "DEFAULT": [],
        }),
        units = [dep + "_archive" for dep in deps] + select({
            "//third_party:target[native]": [],
            "DEFAULT": [":" + app + "-cross", "//third_party:freetype_archive"],
        }),
    )
