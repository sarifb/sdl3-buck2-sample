"""Nix provides SDK locations. Buck configurations choose the target SDK."""
load("@prelude//:rules.bzl", "constraint", "platform")
load("@coldeer//rules:application.bzl", "sdk_toolchain", _flags = "mode_flags")
load("@nix_toolchain//:defs.bzl", "AR", "CC", "CXX")

load("@nix_toolchain//:sdk.bzl", "NATIVE", _MOBILE = "MOBILE", _MINGW = "MINGW", _EM = "EM", _PATH = "CROSS_PATH")

NATIVE_ENV = dict(NATIVE, CC = CC, CXX = CXX, AR = AR)
_TARGETS = ["web", "windows", "android", "ios", "ios-sim"]

MODE = read_config("sample", "mode", "release")

def mode_flags():
    return _flags(MODE)

def _settings(platform):
    if platform == "native":
        return NATIVE_ENV, [], ""
    if MODE == "sanitize":
        return {}, [], "Sanitizers require a native desktop target"
    windows = platform == "windows"
    if windows and not _MINGW:
        return {}, [], "The Windows cross-compiler requires a Linux host"
    prefix = "x86_64-w64-mingw32-" if windows else "em"
    cc = prefix + ("clang" if windows else "cc")
    cxx = prefix + ("clang++" if windows else "++")
    env = {"PATH": (_MINGW if windows else _EM) + "/bin:" + _PATH}
    flags = []
    if platform in ["ios", "ios-sim", "android"]:
        if platform not in _MOBILE:
            return {}, [], "Missing " + platform + " SDK. See README.md for the Nix shell options."
        env = dict(_MOBILE[platform])
        env["MOBILE"] = platform
        if platform == "android":
            env["PATH"] = env["JAVA_HOME"] + "/bin:" + env["BUILD_TOOLS"] + ":" + _PATH
            flags = ["-fPIC"]
        else:
            env["PATH"] = env["LLVM"] + ":" + _PATH
            env["TRIPLE"] = "arm64-apple-ios15.0" + ("-simulator" if platform == "ios-sim" else "")
            flags = ["-target", env["TRIPLE"], "-isysroot", env["SDKROOT"]]
    elif windows:
        env.update({"CC": cc, "CXX": cxx, "RC": prefix + "windres"})
    else:
        if not _EM:
            return {}, [], "Use the Nix development shell for WebAssembly"
        env.update({"CC": cc, "CXX": cxx, "EM_CACHE": _EM + "/share/emscripten/cache", "EMCC_CORES": "2"})
    env["AR"] = AR if platform != "web" else "emar"
    return env, flags, ""

def sdks():
    constraint(name = "target", values = ["native"] + _TARGETS, default = "native", visibility = ["PUBLIC"])
    choices = {"DEFAULT": "native"}
    for name in _TARGETS:
        value = ":target[" + name + "]"
        platform(name = name, constraint_values = [value], visibility = ["PUBLIC"])
        choices[value] = name
    envs, flags, errors = {}, {}, {}
    for key, target in choices.items():
        env, extra, error = _settings(target)
        envs[key], flags[key], errors[key] = env, extra + mode_flags(), error
    sdk_toolchain(name = "sdk", platform = select(choices), env = select(envs), flags = select(flags), error = select(errors), visibility = ["PUBLIC"])

_OPTIONAL = ["png", "wav", "harfbuzz", "plutosvg", "vulkan", "metal"]

_DISABLED = [v for v in read_config("sample", "disable", "").split(",") if v]

def enabled(feature):
    for value in _DISABLED:
        if value not in _OPTIONAL:
            fail("Unknown optional feature: " + value)
    return feature not in _DISABLED
