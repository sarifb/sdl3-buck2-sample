"""Expose source files from verified archives to Buck's native C++ rules."""
load("@prelude//:rules.bzl", "cxx_library")
load(":rules.bzl", "download")

def _file(ctx):
    return [DefaultInfo(default_output = ctx.attrs.tree.project(ctx.attrs.path))]

_file_target = rule(impl = _file, attrs = {"tree": attrs.source(), "path": attrs.string()})

def google_library(name, project, sources, root = "", flags = []):
    download(project)
    tree = ":" + project + "_src"
    srcs = []
    for path in sources:
        target = name + "-" + path
        _file_target(name = target, tree = tree, path = root + "src/" + path)
        srcs.append(":" + target)
    base = "$(location " + tree + ")/" + root
    cxx_library(
        name = name,
        srcs = srcs,
        compiler_flags = ["-std=c++20", "-O2", "-pthread"] + flags,
        preprocessor_flags = ["-I" + base, "-I" + base + "src"],
        exported_preprocessor_flags = ["-isystem", base + "include"],
        exported_linker_flags = ["-pthread"],
        preferred_linkage = "static",
        visibility = ["PUBLIC"],
    )
