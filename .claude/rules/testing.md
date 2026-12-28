---
paths:
  - "Assets/Znalica/Tests/**/*.cs"
---

# Testing Rules

- Every behavior change has a test — happy path, error case, edge case — that **asserts behavior**, not just executes code.
- **Assert the exact value when it is knowable**, not a bound (`<=`, "not empty", "not null"). Derive the expected
  value from the requirement, never from the code under test or by copying its output. Exception: in snapshot, golden-file and
  characterization tests the recorded output is the expectation, so each update is reviewed as a change in behavior.
- **Test through the interface callers use.** An internal refactor should change no test. Never change a test's
  expected value to get it green (a snapshot update is the exception above). When the requirement really changed,
  name it in a comment beside the test.
- **Prefer the real collaborator** when it is fast and deterministic, and a fake for a slow or external one. Mock
  only where the call itself is the behavior, with the real signature checked where the mocking library can.
- **Reach the state under test with real input**, never by patching the project's own code into it: a guard tested that way
  can be dead code and still pass. No real input reaches it → say so instead of writing the test. A fake for something outside
  the project (a timeout, a full disk) is fine.
- **A test that fails in a full run and passes alone has an order or state problem**, and a re-run only hides it.
  Tell your regression from an old flaky test as `docs/process/PR_GATES_RECOVERY.md` → *After a failed run* says. Where to look:
  dependence on test order or leftover state, a clock read inside the code under test, unseeded randomness.
- Run your change's own tests, by name, before and after it (`docs/process/PR_GATES_PRECHECK.md`); fix tests you break in the **same** change: fix the code, update
  calls to an interface the task changed, or update the expectation only where the requirement changed (above).
- Name each test for the scenario it verifies. Never disable or skip one without a written reason.
