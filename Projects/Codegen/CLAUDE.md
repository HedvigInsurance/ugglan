# Codegen

macOS command-line tool that generates Swift code from the committed GraphQL schema using Apollo Codegen, and with `--update-schema` first downloads the schema from the Octopus API. Targets macOS only. Run it through `scripts/codegen.sh`, which builds it into `build/codegen/` and skips the run when its inputs haven't changed.

## Key Files
- `Sources/Codegen/CustomCodegenScript.swift` — Main entry point (`@main`); with `--update-schema` downloads the schema via introspection into `Projects/hGraphQL/GraphQL/schema.graphqls`, cleans derived data, runs Apollo code generation
- `Project.swift` — Tuist project config; declares a macOS app target with ApolloCodegenLib and ArgumentParser dependencies

## Dependencies
- ApolloCodegenLib, ArgumentParser (Swift packages; no internal module dependencies)

## Gotchas
- This is a **macOS app** target, not an iOS framework; it will not appear in iOS builds
- Schema endpoint is hardcoded to `https://apollo-router.dev.hedvigit.com/` (dev environment)
- Generated code goes into `Projects/hGraphQL/Sources/Derived/GraphQL/`, which is gitignored; the scheme pre-actions
  regenerate it via `scripts/codegen.sh` (see `Projects/hGraphQL/CLAUDE.md`)
- `findAllGraphQLFolders` scans `Projects/*` for `Sources/Derived/GraphQL/` folders and deletes them before generating
- Without `--update-schema` it never touches the network: the schema comes from the committed
  `Projects/hGraphQL/GraphQL/schema.graphqls`
- Codegen failures throw, so the tool exits non-zero; `scripts/codegen.sh` then writes no stamp and the next build
  retries
- Has its own Xcode project (`Codegen.xcodeproj`) and workspace, separate from the main Tuist-managed workspace
