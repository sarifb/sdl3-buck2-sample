"""Developer commands that run against the checkout."""
def _format(ctx):
    return [DefaultInfo(), RunInfo(args = cmd_args("clang-format", "-i", ctx.attrs.srcs))]

cpp_format = rule(impl = _format, attrs = {"srcs": attrs.list(attrs.source())})

def _lint(ctx):
    args = cmd_args(ctx.attrs.database[RunInfo].args, "--lint")
    return [DefaultInfo(), RunInfo(args = args)]

cpp_lint = rule(impl = _lint, attrs = {"database": attrs.dep(providers = [RunInfo])})
