#!/usr/bin/env python3
"""Reports, and with --apply updates, the remote Swift packages that have a newer release than the manifests allow.

Reads every `.package(url: ...)` in the Tuist dependency template and the local packages under LocalModules/, looks
up the release tags of each repository with `git ls-remote`, and prints a Markdown report to stdout.

- `.exact` pins are flagged when any newer release exists.
- `.upToNextMajor` / `from:` and `.upToNextMinor` ranges already resolve to the newest release inside the range
  (Package.resolved isn't committed), so they are only flagged when a release outside the range exists.
- Branch and revision requirements are listed but not checked.

The umbrella (HedvigShared) and KMP-NativeCoroutines are skipped: the umbrella is bumped with
scripts/bump-umbrella.sh, and KMP-NativeCoroutines has to match the version the umbrella's Kotlin is built with.

With --apply, every flagged package is moved to its latest release, major versions included: the version in its
requirement is replaced in place, keeping the requirement kind. Run scripts/generate.sh afterwards and build, as a
major update may need code changes.

When GITHUB_OUTPUT is set, writes `has_updates=true|false` to it.

Usage: scripts/check-dependencies.py [--apply]
"""

import argparse
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFESTS = [ROOT / "Tuist/ProjectDescriptionHelpers/Project+DependenciesTemplate.swift"] + sorted(
    (ROOT / "LocalModules").glob("*/Package.swift")
)
EXCLUDED = ["hedviginsurance/umbrella", "rickclephas/kmp-nativecoroutines"]

PACKAGE_URL = re.compile(r'\.package\(\s*url:\s*"(?P<url>[^"]+)"\s*,\s*')
# Requirement forms that follow the URL, both the Tuist (`.exact("1.0")`) and SwiftPM (`exact: "1.0"`) spellings.
REQUIREMENTS = [
    ("exact", re.compile(r'\.exact\(\s*(?:\.init\(stringLiteral:\s*)?"([^"]+)"')),
    ("exact", re.compile(r'exact:\s*"([^"]+)"')),
    ("major", re.compile(r'\.upToNextMajor\(\s*from:\s*"([^"]+)"')),
    ("major", re.compile(r'from:\s*"([^"]+)"')),
    ("minor", re.compile(r'\.upToNextMinor\(\s*from:\s*"([^"]+)"')),
    ("branch", re.compile(r'\.?branch[:(]\s*"([^"]+)"')),
    ("revision", re.compile(r'\.?revision[:(]\s*"([^"]+)"')),
]
RELEASE_TAG = re.compile(r"^v?(\d+)\.(\d+)(?:\.(\d+))?$")


@dataclass
class Dependency:
    url: str
    kind: str
    current: str
    files: list = field(default_factory=list)
    # (manifest, start, end) of each version string, so --apply can replace it in place
    locations: list = field(default_factory=list)
    latest: str = ""
    status: str = ""
    has_update: bool = False


def version_tuple(version):
    """`602.0.0-latest` -> (602, 0, 0); pre-release suffixes are ignored."""
    numbers = [int(n) for n in re.findall(r"\d+", version.split("-")[0])[:3]]
    return tuple(numbers + [0] * (3 - len(numbers)))


def match_requirement(text):
    """Returns the kind and match of the requirement at the start of `text`, or ("unknown", None)."""
    for kind, pattern in REQUIREMENTS:
        requirement = pattern.match(text)
        if requirement:
            return kind, requirement
    return "unknown", None


def parse_manifests():
    dependencies = {}
    for manifest in MANIFESTS:
        text = manifest.read_text()
        for match in PACKAGE_URL.finditer(text):
            url = match.group("url")
            key = url.lower().removesuffix(".git").rstrip("/")
            if any(excluded in key for excluded in EXCLUDED):
                continue
            kind, requirement = match_requirement(text[match.end() :])
            current = requirement.group(1) if requirement else ""
            dependency = dependencies.setdefault(key, Dependency(url=url, kind=kind, current=current))
            dependency.files.append(str(manifest.relative_to(ROOT)))
            if requirement:
                start = match.end() + requirement.start(1)
                dependency.locations.append((manifest, start, match.end() + requirement.end(1)))
    return list(dependencies.values())


def release_tags(url):
    result = subprocess.run(
        ["git", "ls-remote", "--tags", "--refs", url],
        capture_output=True,
        text=True,
        timeout=120,
        env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
    )
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or "git ls-remote failed")
    tags = {}
    for line in result.stdout.splitlines():
        tag = line.rsplit("refs/tags/", 1)[-1]
        if RELEASE_TAG.match(tag):
            tags[version_tuple(tag.lstrip("v"))] = tag.lstrip("v")
    return tags


def check(dependency):
    if dependency.kind in ("branch", "revision"):
        dependency.status = f"⚪ Not checked (tracks {dependency.kind} `{dependency.current}`)"
        return dependency
    if dependency.kind == "unknown":
        dependency.status = "⚠️ Could not read the version requirement"
        return dependency
    try:
        tags = release_tags(dependency.url)
    except Exception as error:  # noqa: BLE001 — one unreachable repository shouldn't stop the report
        dependency.status = f"⚠️ Could not fetch tags: {error}"
        return dependency
    if not tags:
        dependency.status = "⚠️ No release tags found"
        return dependency
    compare(dependency, tags)
    return dependency


def change_kind(current, latest):
    if latest[0] > current[0]:
        return "Major"
    if latest[1] > current[1]:
        return "Minor"
    return "Patch"


def compare(dependency, tags):
    """Sets the latest release, status and has_update of `dependency` from its release tags."""
    current = version_tuple(dependency.current)
    latest = max(tags)
    dependency.latest = tags[latest]
    in_range = {
        "exact": lambda v: v == current,
        "major": lambda v: v[0] == current[0] and v >= current,
        "minor": lambda v: v[:2] == current[:2] and v >= current,
    }[dependency.kind]

    if latest <= current or in_range(latest):
        dependency.status = "✅ Up to date" if dependency.kind == "exact" else "✅ Resolves to the latest"
    else:
        dependency.has_update = True
        dependency.status = f"⬆️ {change_kind(current, latest)} update available"


def apply_updates(updates):
    """Replaces the version of each update in its manifests, from the end of each file so offsets stay valid."""
    edits = {}
    for dependency in updates:
        for manifest, start, end in dependency.locations:
            edits.setdefault(manifest, []).append((start, end, dependency.latest))
    for manifest, replacements in edits.items():
        text = manifest.read_text()
        for start, end, version in sorted(replacements, reverse=True):
            text = text[:start] + version + text[end:]
        manifest.write_text(text)


def requirement_label(dependency):
    return {
        "exact": f"exact `{dependency.current}`",
        "major": f"from `{dependency.current}` (up to next major)",
        "minor": f"from `{dependency.current}` (up to next minor)",
    }.get(dependency.kind, f"{dependency.kind} `{dependency.current}`")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--apply", action="store_true", help="move the flagged packages to their latest release")
    apply = parser.parse_args().apply

    dependencies = parse_manifests()
    with ThreadPoolExecutor(max_workers=8) as pool:
        dependencies = list(pool.map(check, dependencies))
    dependencies.sort(key=lambda d: (not d.has_update, d.url.lower()))
    updates = [d for d in dependencies if d.has_update]

    if apply:
        apply_updates(updates)
        for dependency in updates:
            dependency.status = dependency.status.replace("available", f"applied (was `{dependency.current}`)")

    print("## Swift package dependencies\n")
    if updates and apply:
        print(f"Updated **{len(updates)} of {len(dependencies)}** checked packages to their latest release. "
              "Major updates may need code changes.\n")
    elif updates:
        print(f"**{len(updates)} of {len(dependencies)}** checked packages have a newer release.\n")
    else:
        print(f"All {len(dependencies)} checked packages are up to date.\n")
    print("| Package | Requirement | Latest release | Status | Declared in |")
    print("|---|---|---|---|---|")
    for d in dependencies:
        name = d.url.removesuffix(".git").removeprefix("https://github.com/")
        files = "<br>".join(f"`{f}`" for f in d.files)
        print(f"| [{name}]({d.url.removesuffix('.git')}) | {requirement_label(d)} | {d.latest or '–'} "
              f"| {d.status} | {files} |")
    print("\nNot checked: the umbrella (bump with `scripts/bump-umbrella.sh`) and KMP-NativeCoroutines "
          "(must match the umbrella's Kotlin build).")
    if not apply:
        print("\nTo upgrade: run `scripts/check-dependencies.py --apply` (or edit the version in "
              "`Tuist/ProjectDescriptionHelpers/Project+DependenciesTemplate.swift` or `LocalModules/*/Package.swift`), "
              "then run `scripts/generate.sh`, build, and commit the generated diff.")

    github_output = os.environ.get("GITHUB_OUTPUT")
    if github_output:
        with open(github_output, "a") as output:
            output.write(f"has_updates={'true' if updates else 'false'}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
