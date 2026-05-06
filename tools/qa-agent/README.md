QA Agent — Test Skeleton Generator

What it does
- Scans `force-app/main/default/classes` for Apex classes.
- Detects `@InvocableMethod` and public static methods and generates simple Apex test skeletons for each class (if a matching `*Test.cls` doesn't already exist).
- Generates a `flow-test-plan.md` summarizing scheduled and autolaunched flows and suggested test cases.

Quick start

1. From repository root run:

```bash
cd tools/qa-agent
node index.js scan
```

2. The script writes test skeletons to `force-app/main/default/classes/*.cls` as `*Test.cls` when missing, and creates `tools/qa-agent/flow-test-plan.md`.

Notes
- Generated tests are skeletons and require you to fill in test data creation and assertions.
- This tool is intentionally minimal and does not run deployments or attempt to compile Apex.
- Extend the heuristics in `index.js` to recognize more patterns.
