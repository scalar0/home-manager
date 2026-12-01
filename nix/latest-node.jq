# Select the newest stable Node.js release from https://nodejs.org/dist/index.json.
# The index lists the newest releases first and includes prereleases such as 27.0.0-alpha.
[.[].version | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))]
| first
| ltrimstr("v")
