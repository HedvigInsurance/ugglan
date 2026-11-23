# Codegen

macOS command-line tool (`CustomCodegenScript`, `@main`) that generates Swift types with Apollo Codegen from the
committed schema `Projects/hGraphQL/GraphQL/schema.graphqls`; with `--update-schema` it first downloads the Octopus
schema via introspection into that file. Run it through `scripts/codegen.sh`, which builds it into `build/codegen/`
and skips the run when its inputs haven't changed.

## Dependencies
- ApolloCodegenLib, ArgumentParser (Swift packages; no internal module dependencies)

## Gotchas
- This is a **macOS app** target, not an iOS framework, with its own committed `Codegen.xcodeproj` outside the main
  workspace; `scripts/codegen.sh` builds and runs it with `xcodebuild`.
- The schema endpoint is hardcoded to `https://apollo-router.dev.hedvigit.com/` (dev environment). Without
  `--update-schema` it never touches the network.
- Input is `Projects/hGraphQL/GraphQL/Octopus/`; output goes to `Projects/hGraphQL/Sources/Derived/GraphQL/Octopus/`,
  which is gitignored — the scheme pre-actions regenerate it (see `Projects/hGraphQL/CLAUDE.md`). Before generating,
  it deletes `Sources/Derived/GraphQL/` in every module under `Projects/`.
- Codegen failures throw, so the tool exits non-zero; `scripts/codegen.sh` then writes no stamp and the next build
  retries.
