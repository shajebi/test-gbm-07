---
description: "Legacy alias for /gbm.verify. Use the verify-phase workflow and emit the same evidence/checker artifacts."
scripts:
  sh: scripts/bash/run-tests.sh --json
  ps: scripts/powershell/run-tests.ps1 -Json
artifacts:
  - path: "$FEATURE_DIR/validation/tests-checker.json"
    description: "Short-term canonical verify checker artifact retained as tests-checker.json for compatibility with the legacy /gbm.tests alias"
  - path: ".gobuildme/test-results/<feature>/test-output.md"
    description: "Verify-phase detailed test output"
---

# `/gbm.tests` Legacy Alias

`/gbm.tests` is now a compatibility alias for `/gbm.verify`.

## Output Style Requirements (MANDATORY)

Follow the output style requirements defined in `/gbm.verify`. This alias produces the same artifacts and enforces the same contracts.

## Required Behavior

- Execute the full `/gbm.verify` contract for the active feature.
- Produce the same verify-phase artifacts, including the canonical short-term verify checker `validation/tests-checker.json`.
- Use the same late-phase ordering:
  - `/gbm.implement -> /gbm.verify -> /gbm.review -> /gbm.push`
- Treat any old references to `/gbm.tests` as meaning **Verify**.

## Command Routing

- Preferred command: `/gbm.verify`
- Compatibility only: `/gbm.tests`

If the user invoked `/gbm.tests`, continue with the `/gbm.verify` workflow rather than inventing a separate legacy path.
