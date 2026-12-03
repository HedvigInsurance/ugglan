#!/usr/bin/env bash
# Fails while the pinned umbrella (HedvigShared) version is a pre-release.
#
# A pre-release is published from an unmerged Android branch (the umbrella release workflow run
# from anything but develop) and is named 0.0.<timestamp>-<branch>. It exists so that an iOS PR
# can build against Kotlin that is still in review. It must not reach master: the Kotlin it was
# built from may still change or never merge. Before merging, merge the Android PR, publish a
# release from develop, and run scripts/bump-umbrella.sh.
#
# The pin lives in two committed files, so both are checked. A pin that cannot be read fails too,
# so that a change of format cannot turn this check into one that always passes.

set -euo pipefail

UGGLAN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMPLATE="Tuist/ProjectDescriptionHelpers/Project+DependenciesTemplate.swift"
PROJECT="Dependencies/AppDependencies/AppDependencies.xcodeproj/project.xcproj"

TEMPLATE_PIN="$(sed -nE 's/.*umbrella\.git", \.exact\("([^"]+)"\).*/\1/p' "$UGGLAN_ROOT/$TEMPLATE" | head -n1)"
PROJECT_PIN="$(grep -A3 'HedvigInsurance/umbrella\.git' "$UGGLAN_ROOT/$PROJECT" \
    | sed -nE 's/.*"version": "([^"]+)".*/\1/p' | head -n1 || true)"

FAILED=0
check() {
    local file="$1" pin="$2"
    if [[ -z "$pin" ]]; then
        echo "error: could not find the pinned umbrella version in $file" >&2
        FAILED=1
    elif [[ "$pin" == *-* ]]; then
        echo "error: $file pins the umbrella pre-release $pin" >&2
        FAILED=1
    else
        echo "ok: $file pins $pin"
    fi
}

check "$TEMPLATE" "$TEMPLATE_PIN"
check "$PROJECT" "$PROJECT_PIN"

if [[ "$FAILED" -ne 0 ]]; then
    echo >&2
    echo "A pre-release pin is fine while the PR is in review, but not on master." >&2
    echo "Merge the Android PR, publish the umbrella from develop, then run scripts/bump-umbrella.sh." >&2
    exit 1
fi
