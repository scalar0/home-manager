# Select the newest stable CPython from `uv python list --only-downloads --output-format json`.
# The uv output lists the newest versions first.
[.[] | select(.implementation == "cpython" and .variant == "default" and (.version | test("^[0-9.]+$")))]
| first
| .version
