"""Declare a desktop package and route platform builds to a cross target."""
load("@prelude//:rules.bzl", "alias", "configured_alias", "cxx_binary")
load("@coldeer//rules:defs.bzl", "coldeer_package")

def _run(ctx):
    tree = ctx.attrs.package[DefaultInfo].default_outputs[0]
    return [DefaultInfo(default_output = tree), RunInfo(args = cmd_args(tree, format = "{}/bin/" + ctx.attrs.program))]

_run_package = rule(impl = _run, attrs = {"package": attrs.dep(), "program": attrs.string()})

def application(name, srcs, deps, assets, compiler_flags, linker_flags, platforms, cross, **kwargs):
    cxx_binary(
        name = name + "-bin",
        executable_name = name,
        srcs = srcs,
        compiler_flags = compiler_flags,
        linker_flags = linker_flags,
        deps = deps,
    )
    coldeer_package(
        name = name + "-pkg",
        binaries = [":" + name + "-bin"],
        extra_files = {"bin/" + asset.split("/")[-1]: asset for asset in assets},
    )
    _run_package(name = name + "-desktop", package = ":" + name + "-pkg", program = name)
    cross(name = name + "-cross", srcs = srcs, deps = deps, assets = assets, **kwargs)
    choices = {"DEFAULT": ":" + name + "-desktop"}
    for suffix, (constraint, platform) in platforms.items():
        choices[constraint] = ":" + name + "-cross"
        configured_alias(
            name = name + "-" + suffix,
            actual = ":" + name,
            configured_actual = (":" + name, platform),
        )
    alias(name = name, actual = select(choices))
