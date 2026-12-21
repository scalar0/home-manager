# Input: a Grype report. $derivations: the output of `nix derivation show --recursive`.
# Nixpkgs names a security patch after its CVE. Grype compares only versions, so it does not see the patch.
# A finding with no matching derivation stays in .matches.
def base_name: split("/") | last;

def patch_names:
  (.structuredAttrs.patches? // .env.patches? // [])
  | if type == "array" then map(tostring) else tostring | split(" ") end
  | map(base_name);

# The boundary stops CVE-2026-1234 from matching a patch for CVE-2026-12345.
def names_patch($id): any(.[]; test("(^|[^0-9A-Za-z])" + $id + "([^0-9]|$)"));

($derivations[0] | .derivations // .) as $all
| (
    [$all[] | patch_names as $names | .outputs[]?.path? // empty | {key: base_name, value: $names}]
    | from_entries
  ) as $patches
| if (.matches | type) != "array" then error("Expected a Grype matches array.") else . end
| .matches |= map(
    .vulnerability.id as $id
    | .patched = any(.artifact.locations[]?.path | base_name; ($patches[.] // []) | names_patch($id))
  )
| .patched = (.matches | map(select(.patched)))
| .matches |= map(select(.patched | not))
