#!/usr/bin/env python3
"""Fail if a Claude instruction file references a file or Swift symbol that doesn't exist.

Checks every tracked CLAUDE*.md plus .claude/agents, .claude/rules and .claude/skills. A reference is a backticked token outside code
blocks that is either a file name (Foo.swift, bar.sh, …) or a repo path (scripts/…, Projects/…). It resolves if it
exists relative to the repo root or to the doc's own directory (or its Sources/), or if a tracked file ends with it —
so `Foo.swift` and `Sources/Bar/Foo.swift` both resolve. Bare extensions (`.graphql`) and tokens with placeholders
(<Module>, *, …) are skipped, and so are gitignored paths such as generated GraphQL output, which only exists after a
build.

Backticked identifiers (`HomeStore`, `fetchHomeData()`, `.detent(item:)`) are checked too: every name in them must
appear somewhere in the tracked Swift sources (or a workflow, for workflow names), so a rename or removal fails the check instead of leaving a stale
gotcha. Names that legitimately aren't in the code (Apple APIs the docs say not to use, Xcode tool names, Android
types) go in SYMBOL_ALLOWLIST.

Stale file references were the main way these docs went out of date, so CI runs this next to the generated-files
check. Run it locally with: scripts/check-claude-docs.py
"""

import os
import re
import subprocess
import sys

EXTENSIONS = r"swift|md|sh|py|yml|yaml|json|graphql|xcconfig|plist"
TOKEN = re.compile(r"`([A-Za-z0-9_.@/+-]+)`")
CODE_SPAN = re.compile(r"`([^`\s]+)`")
FILE_LIKE = re.compile(rf"\.({EXTENSIONS})$")
PATH_PREFIXES = ("scripts/", "Projects/", "Dependencies/", "Tuist/", ".github/", ".claude/")
SYMBOL = re.compile(r"[@.]?[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*(?:\([^`]*\))?")
SYMBOL_ALLOWLIST = {
    # Apple APIs the docs mention but the code doesn't (or shouldn't) use
    "AttributedString", "LongPressGesture", "NavigationLink", "ObservationRegistrar", "Picker", "didFinishLaunching",
    # Removed types the docs warn against reintroducing
    "RouterHost",
    # Xcode MCP / Claude tool names, environment, folders
    "BuildProject", "RunSomeTests", "XcodeGlob", "RenderPreview", "Grep", "PATH", "xcuserdata",
    # Android counterpart, private UIKit key built at runtime, size suffixes, placeholders
    "AddonBannerSource", "_sheetInteraction", "XXL", "XXXL", "DependencySuite", "handleX",
}


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout.splitlines()


def main():
    os.chdir(git("rev-parse", "--show-toplevel")[0])
    tracked = git("ls-files")
    tracked_set = set(tracked)
    tracked_dirs = {os.path.dirname(p) for p in tracked}
    for p in list(tracked_dirs):
        while p:
            p = os.path.dirname(p)
            tracked_dirs.add(p)
    basenames = {os.path.basename(p) for p in tracked}
    docs = [
        p for p in tracked
        if re.search(r"(^|/)CLAUDE[^/]*\.md$", p) or re.match(r"\.claude/(agents|rules|skills)/.*\.md$", p)
    ]

    def exists(path):
        path = path.rstrip("/")
        return path in tracked_set or path in tracked_dirs

    def ignored(path):
        return subprocess.run(["git", "check-ignore", "-q", "--no-index", path]).returncode == 0

    words = set()
    for p in tracked:
        if p.endswith(".swift") or p.startswith(".github/workflows/"):
            with open(p, encoding="utf-8", errors="ignore") as f:
                words.update(re.findall(r"\w+", f.read()))

    def missing_symbols(token):
        if not SYMBOL.fullmatch(token) or FILE_LIKE.search(token) or re.fullmatch(r"[0-9a-f]{7,40}", token):
            return []
        if re.search(r"\.(xcworkspace|xcodeproj|xcproj|xcframework|app)$", token):
            return []
        names = re.findall(r"[A-Za-z_][A-Za-z0-9_]*", token.split("(")[0])
        return [n for n in names if len(n) > 2 and n not in words and n not in SYMBOL_ALLOWLIST]

    problems = []
    for doc in docs:
        base = os.path.dirname(doc)
        in_code = False
        with open(doc, encoding="utf-8") as f:
            for number, line in enumerate(f, 1):
                if line.lstrip().startswith("```"):
                    in_code = not in_code
                    continue
                if in_code:
                    continue
                for token in CODE_SPAN.findall(line):
                    for name in missing_symbols(token):
                        problems.append(f"{doc}:{number}: `{token}`: `{name}` isn't in any Swift source")
                for token in TOKEN.findall(line):
                    is_path = token.startswith(PATH_PREFIXES)
                    if re.fullmatch(r"\.[A-Za-z]+", token) or not (FILE_LIKE.search(token) or is_path):
                        continue
                    candidates = [token, os.path.join(base, token), os.path.join(base, "Sources", token)]
                    if any(exists(c) for c in candidates):
                        continue
                    if "/" not in token and token in basenames:
                        continue
                    if "/" in token and any(p.endswith("/" + token) for p in tracked):
                        continue
                    if "/" in token and ignored(token):
                        continue
                    problems.append(f"{doc}:{number}: `{token}` does not exist")

    if problems:
        print("Claude instruction files reference missing files or symbols:", *problems, sep="\n  ")
        print("Update the docs (or the reference) so they match the code.")
        return 1
    print(f"Checked {len(docs)} Claude instruction files: all file and symbol references resolve.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
