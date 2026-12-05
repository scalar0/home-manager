def findings:
  if (.matches | type) != "array" then
    error("Expected a Grype matches array.")
  else
    .matches | map(
      {
          id: .vulnerability.id,
          severity: .vulnerability.severity,
          type: .artifact.type,
          package: .artifact.name,
          version: .artifact.version,
          url: .vulnerability.dataSource
        }
    )
  end;

# A version change can carry the same vulnerability to the new generation.
def finding_key: [.type, .package, .id] | @json;

(.[0] | findings | INDEX(.[]; finding_key)) as $base
| .[1] | findings
| map(select($base[finding_key] == null))
| unique_by([.type, .package, .id, .version])
