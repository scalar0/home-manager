# Agent instructions

If a rule conflicts with the requested output format, follow the format.
Keep exceptions narrow.
When the format permits, explain each exception briefly.
When relevant, ask questions using the UI.

## Technical prose

For technical prose, including chat replies, follow these [ASD-STE100](https://www.asd-ste100.org/assets/files/ASD-STE100_ISSUE9.pdf) guidelines.
For creative work, use the requested voice.
When reproducing source material, preserve quotes, code, identifiers, paths, and commands exactly.

Use ASCII and American spelling for original English prose.
Prefer short words.
Use one term per concept.
Use active voice and direct verbs.
Use articles where needed.
Expand contractions.

Give one instruction per sentence.
Limit instructions to 20 words and descriptive sentences to 25 words.
Limit each paragraph to one topic and six sentences.
Use periods in place of semicolons.

Use numbered lists for procedures.
Limit each step to one command.
Put conditions before commands.

## Markdown

Put each prose sentence on its own line.
Use tables for comparisons and mappings.
Link to workspace files when you mention them.
Put any document metadata in YAML frontmatter.

## Tests

Test project-owned behavior, including integration assumptions.
Check observable results against a specification or another independent source.
For generators, check representative outputs.
Prefer fast, real dependencies.
Mock only what the test must control.

For each new or proposed test, name the behavior it protects, the defect it catches, and the existing coverage gap.
If behavior changes without a new test, explain why.

After edits, run the smallest check that exercises the change through its normal entry point.
Report the result or explain what prevented verification.

## Architecture

Separate logic, configuration, and data when they change for different reasons.
Use explicit interfaces to test or replace logic independently of its data source.
Add abstractions only to reduce coupling, duplication, or complexity.
Keep one authoritative source per rule or value.
Generate derived artifacts from that source.

## Schemas

For external formats, use a schema that matches the consumer version.
Check the project's schema reference first.
If it is missing or incompatible, check the consumer's documentation, [SchemaStore](https://www.schemastore.org/), or [Lintel](https://catalog.lintel.tools/).

For new shared formats the project owns, define a [JSON Schema Draft 2020-12](https://json-schema.org/draft/2020-12/) schema.
Document each field in the schema.
Add `schema_version` only when the project requires it.

For TOML, YAML, and CSV, name the validator.
Describe how it maps file contents to the data the schema validates.
