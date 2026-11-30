#!/usr/bin/env bash
# Generates the Apollo GraphQL code (Projects/hGraphQL/Sources/Derived/GraphQL, not committed) from the committed
# schema (Projects/hGraphQL/GraphQL/schema.graphqls) and the .graphql operations next to it.
#
#   scripts/codegen.sh                  Generate, skipped when the inputs haven't changed since the last run
#   scripts/codegen.sh --update-schema  Download the latest dev schema first, then generate (commit the schema)
#   scripts/codegen.sh --force          Generate even if the inputs haven't changed
#   scripts/codegen.sh --check          Only verify the generated code is up to date (exit 1 if not)
#
# The Ugglan, Hedvig and Ugglan-Workspace schemes run this as a build pre-action, and the hGraphQL target runs
# --check as its first build phase, because Xcode ignores pre-action failures.
set -euo pipefail

cd "$(dirname "$0")/.."

MODE=generate
CODEGEN_ARGS=()
case "${1:-}" in
    "") ;;
    --update-schema) MODE=force; CODEGEN_ARGS=(--update-schema) ;;
    --force) MODE=force ;;
    --check) MODE=check ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
esac

OUTPUT_DIR=Projects/hGraphQL/Sources/Derived/GraphQL/Octopus
BUILD_DIR=build/codegen
STAMP="$BUILD_DIR/inputs.sha256"
LOG="$BUILD_DIR/codegen.log"

# Everything the output depends on: the schema, the operations and the generator itself
inputs_hash() {
    find Projects/hGraphQL/GraphQL Projects/Codegen/Sources Projects/Codegen/Project.swift -type f \
        -not -name .DS_Store -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -d' ' -f1
}

is_up_to_date() {
    [[ -f "$STAMP" && -d "$OUTPUT_DIR" && "$(cat "$STAMP")" == "$(inputs_hash)" ]]
}

if [[ "$MODE" == check ]]; then
    if ! is_up_to_date; then
        # Surface why the pre-action's run failed, since Xcode doesn't show pre-action output
        failure=$(grep -v '^\[DEBUG' "$LOG" 2>/dev/null | grep -m1 -iE 'error' || true)
        if [[ -n "$failure" ]]; then
            echo "error: GraphQL codegen failed: $failure" >&2
            echo "error: Fix the .graphql files (or schema.graphqls) and build again. Full log: $PWD/$LOG" >&2
        else
            echo "error: The generated GraphQL code is missing or out of date. Build the Ugglan, Hedvig or" \
                "Ugglan-Workspace scheme (they generate it in a pre-action) or run scripts/codegen.sh." \
                "Log of the last run: $PWD/$LOG" >&2
        fi
        exit 1
    fi
    exit 0
fi

if [[ "$MODE" == generate ]] && is_up_to_date; then
    echo "GraphQL code is up to date"
    exit 0
fi

mkdir -p "$BUILD_DIR"
rm -f "$STAMP"

# Inside a scheme pre-action the environment carries the iOS build's settings (SDKROOT, ARCHS, ...), which would
# leak into the nested macOS build, so build the generator with a clean environment
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" ${DEVELOPER_DIR:+DEVELOPER_DIR="$DEVELOPER_DIR"} \
    xcodebuild build -quiet \
    -project Projects/Codegen/Codegen.xcodeproj \
    -scheme Codegen \
    -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath "$BUILD_DIR/DerivedData"

PRODUCTS="$BUILD_DIR/DerivedData/Build/Products/Release"
DYLD_FRAMEWORK_PATH="$PRODUCTS" DYLD_LIBRARY_PATH="$PRODUCTS" \
    "$PRODUCTS/Codegen.app/Contents/MacOS/Codegen" ${CODEGEN_ARGS[@]+"${CODEGEN_ARGS[@]}"}

# Hash after generating, so a --update-schema run records the downloaded schema
inputs_hash > "$STAMP"
