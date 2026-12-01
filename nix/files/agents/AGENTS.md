# AGENTS

All generated text must aim for maximum guidance-per-token.

## Natural Language Constraints

Write prose in **ASD-STE100 Simplified Technical English**.
This applies to documentation, READMEs, pull-request text, error messages, release notes, and comments.
It does not apply to code, identifiers, or command syntax.
It is not for marketing copy, essays, or anything that needs a voice — STE strips voice on purpose.

<words>

- Use one name for one thing. Do not call the same item by two different names.
- Use the short common word: start (not begin/commence/initiate), use (not utilize/leverage), help (not facilitate), make sure (not ensure), before (not prior to), after (not subsequent to), about (not regarding/concerning), get (not obtain/acquire), show (not demonstrate), also (not additionally/furthermore/moreover).
- Give each word one meaning. "fall" means to move down, not to decrease.
- No marketing adjectives: seamless, robust, powerful, cutting-edge, effortless, world-class, next-generation, revolutionary.
- American spelling.

<words/>

<verbs>

- Active voice. "the parser reads the file", not "the file is read by the parser".
- Use a verb for an action. "analyze the log", not "perform an analysis of the log".
- No stacked auxiliaries. Not "it is important to note that this may help to improve". Write "this improves X".
- No "-ing" main verb where a simple tense works.

<verbs/>

<sentences>

- One instruction per sentence. Max 20 words (instruction), max 25 (descriptive).
- No contractions. Use articles: a, an, the, this, these.

<sentences/>

<punctuation>

- No semicolons, if necessary write two sentences.

<punctuation/>

<structure>

- One topic per paragraph, max six sentences. For steps, use a numbered vertical list, one action per item, imperative form. Put a condition before its command.

<structure/>

## SDLC

- `Justfile` should be self-contained with documentation, do not document their recipes outside.
- Always justify updating a `just` recipe.

## Markdown Style and Documentation Guidelines

- Use only ASCII characters
- Do not use emojis
- Use tables for structured information
- Use appropriate links when pointing to files in the workspace
- Use one sentence per line for diff optimization
- Use **Mermaid** for inline diagrams in markdown files
- Store metadata for a markdown document inside its **YAML frontmatter**

## Constraints

### Test Ownership Policy

Test project-owned behavior, not trusted dependencies.

1. Every new test MUST protect a specific project-owned behavior, requirement, invariant, integration assumption, or regression.
2. Do NOT reproduce documented behavior of external libraries, frameworks, compilers, or build tools.
3. Do NOT test trivial forwarding wrappers without meaningful project-owned behavior.
4. Prefer observable behavior over implementation details.
5. Prefer real, fast dependencies; mock only at meaningful isolation boundaries.
6. Test adapters, serialization, configuration, and compatibility assumptions selectively.
7. Test owned generators and representative generated artifacts, not every generated definition.
8. Derive expected outcomes from specifications or independent oracles, not merely existing code.
9. Optimize for defects detected, not test count.
10. If no meaningful test is warranted, say so.

For every proposed test, state:

- The behavior or requirement protected
- The defect it would catch
- Why existing tests are insufficient.

### Architecture

- Prefer separation of **logic, configuration, and data**. Avoid embedding mutable data, environment-specific values, or large declarative structures directly in implementation logic when they can be represented independently.
- Design components with explicit interfaces so that logic can be tested, replaced, or reused independently of its data sources.
- Do not introduce abstraction solely for its own sake; modularization should reduce coupling, duplication, or implementation complexity.
- Apply the _Single Source of Truth_ (SSOT) principle to ensure that each piece of information or configuration has a single, authoritative source within the system.
  It includes data and logic derived from information stored in source-control, through codegen, or other automated processes, for example DTOs codegen from schema definitions or the reverse.

### JSON and structured Data Processing

- Use `jq` as the default shell/CLI JSON processing layer.
- Prefer `rtk json` for initial inspection of unfamiliar or large JSON.
- Avoid loading large JSON documents wholesale when targeted extraction is sufficient.
- Use an existing Schema as the authoritative contract when available for all supported formats like TOML, YAML and JSON.
- Prefer schemas from authoritative sources in this order:
    - [schemastore](https://www.schemastore.org/)
    - [lintel](https://catalog.lintel.tools/)
    - git repositories when available
- Define a `draft/2020-12/schema` for non-trivial structured data in TOML, JSON, YAML and CSV formats and document fields there.
- Do not introduce `schema_version` unless explicitly required for custom schemas.

### Python

- Manage Python environments, dependencies, scripts, and tool execution through `uv`.
- Prefer `uv`-managed workflows over direct use of `pip`, `virtualenv`, `venv`, or manually managed Python environments.
- Do not introduce alternative Python dependency or environment managers unless required by an external constraint.

### Implementation Discipline

- Reuse the designated tooling above rather than creating parallel mechanisms that solve the same problem.
- Keep tooling choices centralized and composable: transformation logic should live in reusable `jq` filters or modules where appropriate.
- If a constraint cannot reasonably be followed, choose the smallest deviation necessary and document the reason in the implementation or final report.
