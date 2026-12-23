#!/usr/bin/env python3
"""Fail if a Claude instruction file references a file or Swift symbol that doesn't exist.

Checks every tracked CLAUDE*.md plus .claude/agents, .claude/rules and .claude/skills. A reference is a backticked
token outside code blocks that is either a file name (Foo.swift, bar.sh, …) or a repo path (scripts/…,
Projects/…). It resolves if it exists relative to the repo root or to the doc's own directory (or its Sources/), or
if a tracked file ends with it — so `Foo.swift` and `Sources/Bar/Foo.swift` both resolve. Bare extensions
(`.graphql`) and tokens with placeholders (<Module>, *, …) are skipped, and so are gitignored paths such as generated
GraphQL output, which only exists after a build.

Backticked identifiers (`HomeStore`, `fetchHomeData()`, `.detent(item:)`) are checked too: every name in them must
appear somewhere in the tracked Swift sources (or a workflow, for workflow names), so a rename or removal fails the
check instead of leaving a stale gotcha. Names that legitimately aren't in the code (Apple APIs the docs say not to
use, Xcode tool names, Android types) go in SYMBOL_ALLOWLIST.

Stale file references were the main way these docs went out of date, so the ClaudeDocsCheck workflow runs this on
every PR. Run it locally with: scripts/check-claude-docs.py
"""

import os
import re
import subprocess
import sys

EXTENSIONS = r"swift|md|sh|py|yml|yaml|json|graphql|xcconfig|plist"
TOKEN = re.compile(r"`([\w.@/+-]+)`")
CODE_SPAN = re.compile(r"`([^`\s]+)`")
FILE_LIKE = re.compile(rf"\.({EXTENSIONS})$")
BUNDLE_LIKE = re.compile(r"\.(xcworkspace|xcodeproj|xcproj|xcframework|app)$")
BARE_EXTENSION = re.compile(r"\.[A-Za-z]+")
GIT_HASH = re.compile(r"[0-9a-f]{7,40}")
PATH_PREFIXES = ("scripts/", "Projects/", "Dependencies/", "Tuist/", ".github/", ".claude/")
SYMBOL = re.compile(r"[@.]?[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*(?:\([^`]*\))?")
NAME = re.compile(r"[A-Za-z_]\w*")
SYMBOL_ALLOWLIST = {
    # Apple APIs the docs mention but the code doesn't (or shouldn't) use
    "AttributedString", "LongPressGesture", "NavigationLink", "ObservableObject", "ObservationRegistrar", "Picker",
    "didFinishLaunching",
    # Removed types the docs warn against reintroducing
    "RouterHost",
    # Xcode MCP / Claude tool names, environment, folders
    "BuildProject", "RunSomeTests", "XcodeGlob", "RenderPreview", "Grep", "PATH", "xcuserdata",
    # Android counterpart, private UIKit key built at runtime, size suffixes, placeholders
    "AddonBannerSource", "_sheetInteraction", "XXL", "XXXL", "DependencySuite", "handleX",
}


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout.splitlines()


def is_gitignored(path):
    return subprocess.run(["git", "check-ignore", "-q", "--no-index", path]).returncode == 0


class Repo:
    """What the tracked tree contains: paths, directories, file names and the words in Swift sources / workflows."""

    def __init__(self):
        self.tracked = git("ls-files")
        self.tracked_set = set(self.tracked)
        self.dirs = set()
        for path in self.tracked:
            parent = os.path.dirname(path)
            while parent and parent not in self.dirs:
                self.dirs.add(parent)
                parent = os.path.dirname(parent)
        self.basenames = {os.path.basename(p) for p in self.tracked}
        self.words = set()
        for path in self.tracked:
            if path.endswith(".swift") or path.startswith(".github/workflows/"):
                with open(path, encoding="utf-8", errors="ignore") as f:
                    self.words.update(re.findall(r"\w+", f.read()))

    def docs(self):
        return [
            p for p in self.tracked
            if re.search(r"(^|/)CLAUDE[^/]*\.md$", p) or re.match(r"\.claude/(agents|rules|skills)/.*\.md$", p)
        ]

    def exists(self, path):
        path = path.rstrip("/")
        return path in self.tracked_set or path in self.dirs

    def resolves(self, token, base):
        """A file-like token resolves if it is a tracked path (from the root, the doc's dir or its Sources/), the
        name of a tracked file, the tail of a tracked path, or a gitignored path (generated output)."""
        candidates = (token, os.path.join(base, token), os.path.join(base, "Sources", token))
        if any(self.exists(c) for c in candidates):
            return True
        if "/" not in token:
            return token in self.basenames
        return any(p.endswith("/" + token) for p in self.tracked) or is_gitignored(token)

    def missing_symbols(self, token):
        """Names in a backticked identifier that appear in no Swift source or workflow."""
        if not SYMBOL.fullmatch(token) or FILE_LIKE.search(token) or BUNDLE_LIKE.search(token):
            return []
        if GIT_HASH.fullmatch(token):
            return []
        names = NAME.findall(token.split("(")[0])
        return [n for n in names if len(n) > 2 and n not in self.words and n not in SYMBOL_ALLOWLIST]


def is_file_reference(token):
    if BARE_EXTENSION.fullmatch(token):
        return False
    return bool(FILE_LIKE.search(token)) or token.startswith(PATH_PREFIXES)


def prose_lines(doc):
    """(line number, line) for every line outside fenced code blocks."""
    in_code = False
    with open(doc, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            if line.lstrip().startswith("```"):
                in_code = not in_code
            elif not in_code:
                yield number, line


def check_doc(repo, doc):
    base = os.path.dirname(doc)
    problems = []
    for number, line in prose_lines(doc):
        for token in CODE_SPAN.findall(line):
            for name in repo.missing_symbols(token):
                problems.append(f"{doc}:{number}: `{token}`: `{name}` isn't in any Swift source")
        for token in TOKEN.findall(line):
            if is_file_reference(token) and not repo.resolves(token, base):
                problems.append(f"{doc}:{number}: `{token}` does not exist")
    return problems


def main():
    os.chdir(git("rev-parse", "--show-toplevel")[0])
    repo = Repo()
    docs = repo.docs()
    problems = [problem for doc in docs for problem in check_doc(repo, doc)]

    if problems:
        print("Claude instruction files reference missing files or symbols:", *problems, sep="\n  ")
        print("Update the docs (or the reference) so they match the code.")
        return 1
    print(f"Checked {len(docs)} Claude instruction files: all file and symbol references resolve.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
