"""Nix provides SDK locations. Buck configurations choose the target SDK."""
load("@prelude//:rules.bzl", "constraint", "platform")
load("@nix_toolchain//:defs.bzl", "AR", "CC", "CXX")

load("@nix_toolchain//:sdk.bzl", "NATIVE", _MOBILE = "MOBILE", _MINGW = "MINGW", _EM = "EM", _PATH = "CROSS_PATH")

NATIVE_ENV = dict(NATIVE, CC = CC, CXX = CXX, AR = AR)
Sdk = provider(fields = ["platform", "env", "flags"])
_TARGETS = ["web", "windows", "android", "ios", "ios-sim"]

MODE = read_config("sample", "mode", "release")
_MODES = {
    "release": ["-O2"],
    "debug": ["-O0", "-g"],
    "size": ["-Oz", "-DNDEBUG"],
    "sanitize": ["-O1", "-g", "-fsanitize=address,undefined", "-fno-omit-frame-pointer"],
}
def mode_flags():
    if MODE not in _MODES:
        fail("Unknown sample.mode: " + MODE + ". Choose " + ", ".join(_MODES.keys()))
    return _MODES[MODE]

def _toolchain(ctx):
    if ctx.attrs.platform == "native":
        return [DefaultInfo(), Sdk(platform = "native", env = NATIVE_ENV, flags = mode_flags())]
    if MODE == "sanitize":
        fail("Sanitizers require a native desktop target")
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
            fail("Missing " + platform + " SDK. See README.md for the Nix shell options.")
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
            fail("Use the default Nix development shell for WebAssembly")
        env.update({"CC": cc, "CXX": cxx, "EM_CACHE": _EM + "/share/emscripten/cache", "EMCC_CORES": "2"})
    env["AR"] = AR if platform != "web" else "emar"
    return [DefaultInfo(), Sdk(platform = platform, env = env, flags = flags + mode_flags())]

_sdk = rule(impl = _toolchain, is_toolchain_rule = True, attrs = {"platform": attrs.string()})

def sdks():
    constraint(name = "target", values = ["native"] + _TARGETS, default = "native", visibility = ["PUBLIC"])
    choices = {"DEFAULT": "native"}
    for name in _TARGETS:
        value = ":target[" + name + "]"
        platform(name = name, constraint_values = [value], visibility = ["PUBLIC"])
        choices[value] = name
    _sdk(name = "sdk", platform = select(choices), visibility = ["PUBLIC"])

_OPTIONAL = ["png", "wav", "harfbuzz", "plutosvg", "vulkan", "metal"]

_DISABLED = [v for v in read_config("sample", "disable", "").split(",") if v]

def enabled(feature):
    for value in _DISABLED:
        if value not in _OPTIONAL:
            fail("Unknown optional feature: " + value)
    return feature not in _DISABLED
