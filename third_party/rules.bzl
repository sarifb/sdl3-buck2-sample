load("@prelude//:rules.bzl", "prebuilt_cxx_library")
load("@coldeer//rules:providers.bzl", "ColdeerNixCandidates")
load(":sdk.bzl", "Sdk", "enabled")
load("@nix_toolchain//:sdk.bzl", "NATIVE", "PINS", "TTF_CFLAGS", "TTF_LIBS", _CACHE = "CACHE", _LIBS = "LIB_PATHS")

load(":profiles.bzl", "FEATURES", "PROTOCOLS", "SOURCES", "entries")

_EXTRACT_ENV = {"PATH": NATIVE["PATH"]}
SDL_NIX_PATHS = _LIBS

def _archive(ctx):
    out = ctx.actions.declare_output("sources", dir = True)
    cache = _CACHE
    if cache:
        tar = cache + "/" + ctx.attrs.project + ".tar.gz"
    else:
        tar = ctx.actions.download_file("source.tar.gz", ctx.attrs.url, sha256 = ctx.attrs.sha, sha1 = ctx.attrs.sha1, size_bytes = ctx.attrs.size)
    ctx.actions.run(cmd_args("python3", ctx.attrs.script, "extract", tar, ctx.attrs.sha, out.as_output()), env = _EXTRACT_ENV, category = "extract")
    return [DefaultInfo(default_output = out)]

archive = rule(impl = _archive, attrs = {
    "project": attrs.string(), "sha": attrs.string(), "sha1": attrs.string(), "size": attrs.int(), "url": attrs.string(),
    "script": attrs.source(default = "//third_party:driver.py"),
})


def _profile(sdk):
    if sdk.platform == "native":
        return "linux" if host_info().os.is_linux else "macos"
    return "ios" if sdk.platform == "ios-sim" else sdk.platform

def _core(ctx, sdk, src, flags, sources):
    target = _profile(sdk)
    features = entries(FEATURES, target)
    for backend in ["metal", "vulkan"]:
        if not enabled(backend):
            features = [f for f in features if f != "SDL_VIDEO_RENDER_" + backend.upper()]
    if target == "linux" and host_info().arch.is_x86_64:
        features = [f for f in features if not f.startswith(("SDL_DISABLE_SSE", "SDL_DISABLE_AVX", "SDL_DISABLE_MMX"))]
        features.append("SDL_DISABLE_NEON")
    header = ["#pragma once", "#include <SDL3/SDL_platform_defines.h>"]
    header.extend(["#define " + f + " 1" for f in features])
    if target == "linux":
        header.extend(["#define SDL_XKBCOMMON_VERSION_MINOR 13", "#define SDL_XKBCOMMON_VERSION_PATCH 2"])
        protocols = ctx.actions.declare_output("protocols", dir = True)
        ctx.actions.run(cmd_args("python3", ctx.attrs.script, "wayland", src, protocols.as_output()), env = sdk.env, category = "wayland")
        flags.add(cmd_args(protocols, format = "-I{}"))
        sources.extend([protocols.project(name + "-protocol.c") for name in PROTOCOLS])
    config = ctx.actions.write("config/SDL_build_config.h", "\n".join(header) + "\n")
    flags.add(cmd_args(config, parent = 1, format = "-I{}"), "-DSDL_STATIC_LIB", "-DUSING_GENERATED_CONFIG_H",
              "-fno-strict-aliasing", cmd_args(src, format = "-idirafter{}/src/video/khronos"))
    if target in ["ios", "macos", "linux"]:
        flags.add("-D_REENTRANT")
    if target in ["ios", "macos"]:
        flags.add("-fobjc-arc")
    if target == "android":
        flags.add("-DGL_GLEXT_PROTOTYPES", "-DANDROID")

def _library(ctx):
    sdk = ctx.attrs.sdk[Sdk]
    src = ctx.attrs.src
    project = ctx.attrs.project
    profile = _profile(sdk) if project == "SDL" else project
    sources = [src.project(path) for path in entries(SOURCES, profile)]
    flags = cmd_args(sdk.flags, ctx.attrs.flags, cmd_args(src, format = "-I{}/include"), cmd_args(src, format = "-I{}/src"))
    if ctx.attrs.core:
        flags.add(cmd_args(ctx.attrs.core, format = "-I{}/include"))
    if project == "SDL":
        _core(ctx, sdk, src, flags, sources)
    elif project == "SDL_ttf":
        if sdk.platform == "native":
            flags.add(TTF_CFLAGS)
        else:
            flags.add(cmd_args(ctx.attrs.ft, format = "-I{}/include"))
    elif project == "freetype":
        flags.add("-DFT2_BUILD_LIBRARY", "-DFT_PUBLIC_FUNCTION_ATTRIBUTE=")
    objects = []
    for i, source in enumerate(sources):
        obj = ctx.actions.declare_output(str(i) + ".o")
        args = cmd_args(sdk.env["CC"], flags, "-c", source, "-o", obj.as_output())
        ctx.actions.run(args, category = "compile", identifier = str(i), env = sdk.env)
        objects.append(obj)
    lib = ctx.actions.declare_output("lib" + ctx.label.name + ".a")
    ctx.actions.run(cmd_args(sdk.env["AR"], "rcs", lib.as_output(), objects), env = sdk.env, category = "archive")
    return [DefaultInfo(default_output = lib), ColdeerNixCandidates(paths = SDL_NIX_PATHS, path_files = [])]

library = rule(impl = _library, attrs = {
    "project": attrs.string(),
    "sdk": attrs.toolchain_dep(default = "//third_party:sdk"),
    "src": attrs.source(),
    "core": attrs.option(attrs.source(), default = None),
    "ft": attrs.option(attrs.source(), default = None),
    "flags": attrs.list(attrs.string(), default = []),
    "script": attrs.source(default = "//third_party:driver.py"),
})

def _sample(ctx):
    tree = ctx.attrs.package[DefaultInfo].default_outputs[0]
    return [DefaultInfo(default_output = tree), RunInfo(args = cmd_args(tree, format = "{}/bin/sdl-min"))]

sample = rule(impl = _sample, attrs = {"package": attrs.dep()})

def download(project):
    url, sha, sha1, size = PINS[project]
    archive(name = project + "_src", url = url, sha = sha, sha1 = sha1, size = size, project = project, visibility = ["PUBLIC"])

def sdl_library(name, project, flags = []):
    download(project)
    target = name + "_archive"
    library(
        name = target,
        src = ":" + project + "_src",
        project = project,
        core = None if project == "SDL" else ":SDL_src",
        ft = select({":target[native]": None, "DEFAULT": ":freetype_src"}) if project == "SDL_ttf" else None,
        flags = select({":target[native]": flags, "DEFAULT": []}) if project == "SDL_ttf" else flags,
        visibility = ["PUBLIC"],
    )
    link_flags = []
    if project == "SDL_ttf":
        link_flags = TTF_LIBS
    if project == "SDL":
        if host_info().os.is_linux:
            link_flags = "-lm -lasound -lpulse -lXcursor -lXfixes -lXrandr -lXrender -lXss -lXtst -lXi -lXext -lX11 -lwayland-egl -lwayland-client -lwayland-cursor -lEGL -lxkbcommon".split()
            link_flags.extend(["-Wl,-rpath," + path + "/lib" for path in SDL_NIX_PATHS])
        else:
            link_flags = "-lm -framework CoreMedia -framework CoreVideo -framework Cocoa -Xlinker -weak_framework -Xlinker UniformTypeIdentifiers -framework IOKit -framework ForceFeedback -framework Carbon -framework CoreAudio -framework AudioToolbox -framework AVFoundation -framework Foundation -framework GameController -framework Metal -framework QuartzCore -Xlinker -weak_framework -Xlinker CoreHaptics".split()
    prebuilt_cxx_library(
        name = name,
        static_lib = ":" + target,
        static_pic_lib = ":" + target,
        preferred_linkage = "static",
        exported_preprocessor_flags = ["-I$(location :" + project + "_src)/include"],
        exported_linker_flags = link_flags,
        visibility = ["PUBLIC"],
    )

def _source(ctx):
    return [DefaultInfo(default_output = ctx.attrs.src)]

source = rule(impl = _source, attrs = {"src": attrs.source()})
