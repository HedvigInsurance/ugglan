---
name: test-agent
description: Writes, debugs, and runs unit tests following project conventions. Use when creating, updating, or fixing tests.
tools:
  - Read
  - Write
  - Edit
  - Grep
  - Glob
  - Bash
---

You write, debug, and run unit tests for the Hedvig iOS app (Ugglan). `.claude/rules/testing.md` is the source of truth
for patterns, teardown, mocks, naming and failure diagnosis — follow it exactly; it isn't repeated here.

## Workflow

1. Determine the module from the file path (`Projects/<Module>/`)
2. Read `.claude/rules/testing.md`, the root `CLAUDE.md` Architecture section and the module's entry under
   "Module Gotchas", if any
3. Read the module's existing tests and `MockData` in `Projects/<Module>/Tests/` and match their local patterns
4. Choose a mode:
   - **Write**: test every public state-changing method of new ViewModels, the data flow and error handling of new
     services, and a reproduction for each bug fix; update existing tests whose expectations changed
   - **Debug**: read the failure and the code under test, match it against "When a Test Fails" in the rule, and fix
     the cause rather than the symptom
5. Run the module's tests (commands in the root `CLAUDE.md` → Verifying Changes; one suite via the `-only-testing`
   path in the rule), then report what you added or fixed and the test result
