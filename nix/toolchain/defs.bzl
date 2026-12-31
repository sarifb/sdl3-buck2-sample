load(":inputs.bzl", _inputs = "inputs")

RUSTC = _inputs["RUSTC"]
RUSTDOC = _inputs["RUSTDOC"]
CLIPPY = _inputs["CLIPPY"]
CC = _inputs["CC"]
CXX = _inputs["CXX"]
AR = _inputs["AR"]
LLD = _inputs["LLD"]
PYTHON = _inputs["PYTHON"]
RUST_NIX_PATHS = _inputs["RUST_NIX_PATHS"]
CXX_NIX_PATHS = _inputs["CXX_NIX_PATHS"]
CXX_RUNTIME_LINK_FLAGS = _inputs["CXX_RUNTIME_LINK_FLAGS"]
