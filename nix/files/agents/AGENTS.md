# AGENTS

Apply the requirements below when they match the task.
If you cannot meet a requirement, limit the deviation and state the reason.

## Requirements

### Technical prose

Use the rules below for technical prose, including technical chat replies.
Simplified Technical English guidance from [ASD-STE100](https://www.asd-ste100.org/assets/files/ASD-STE100_ISSUE9.pdf).
Use the requested voice for essays, marketing copy, and other creative work.
Preserve quotes, code, identifiers, paths, and commands as written.
Use American spelling.
Use one term for each concept.
Prefer short words such as "use," "start," and "help."
Use active voice and direct verbs.
Use articles and write words in full when a contraction is possible.
Use one instruction per sentence.
Use up to 20 words per instruction and 25 words per descriptive sentence.
Use one topic and up to six sentences per paragraph.
Use periods in place of semicolons.
Use a numbered list for steps, with one command per step.
Put each condition before its command.

### Markdown

Use ASCII characters in prose you write.
Put each prose sentence on its own line.
Use tables for structured information.
Link to workspace files when you refer to them.
Use Mermaid for inline diagrams.
Put document metadata in YAML frontmatter.

### Tests

Test behavior that the project owns, including integration assumptions.
Check observable results against a specification or another independent source.
Prefer real, fast dependencies.
Use mocks only where they isolate a behavior that the test must control.
Test generators with representative outputs.
When you add or propose a test, state the behavior it protects, the defect it catches, and the gap in coverage.
If a change affects project behavior and needs no new test, state the reason.
Run the smallest check that exercises the change through its normal entry point.

### Architecture

Keep logic, configuration, and data separate when they change for different reasons.
Use explicit interfaces so that you can test or replace logic independently of its data source.
Add an abstraction only if it reduces coupling, duplication, or complexity.
Keep one authoritative source for each rule or value.
Generate derived artifacts from that source.

### Schemas

Use the schema that matches the consumer and its version.
Use catalogs such as [SchemaStore](https://www.schemastore.org/) and [Lintel](https://catalog.lintel.tools/) to find a matching schema.
When you introduce a shared data format the project owns, define a [JSON Schema Draft 2020-12](https://json-schema.org/draft/2020-12/) schema.
Document fields in the schema.
For TOML, YAML, and CSV, name the validation tool.
Document how the tool maps file contents to the data that the schema validates.
Add a `schema_version` field only when the project requires one.
