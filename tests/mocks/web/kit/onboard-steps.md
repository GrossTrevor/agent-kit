# Mock onboarding steps

Synthetic: every tool here is made up. The mock kit's onboard skill names this file (ONBOARD_STEPS_FILE).

1. Run `mock-check-tools` and install anything it reports missing.
2. Run `mockpkg install` once in the repo root, so `mock_deps` exists before the first fast run.
3. Find the unit runner (`mocktest` or `mockunit`) in each package's manifest, and note any package with none.
4. Note where `mockprop` property tests live, if any, so the full run can find them.
5. List the repo's outward-facing commands (`mockhost`, `mockorm`) for the deny list.
