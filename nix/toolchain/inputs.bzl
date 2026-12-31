"""Read the immutable configuration passed by the Nix shell."""
def _settings():
    data = read_root_config("sample", "sdk")
    if not data:
        fail("Enter nix develop before running Buck2")
    return json.decode(data)

inputs = _settings()
