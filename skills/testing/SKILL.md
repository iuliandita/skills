---
name: testing
description: >
  Unit, integration, E2E, load, and a11y tests: pytest, vitest/jest, Playwright, fixtures, mocks, coverage. Use for adding tests or fixing flaky suites.
license: MIT
compatibility: "Requires one or more of: vitest, jest, pytest, go test, cargo test, playwright. Optional: k6 (load tests), @axe-core/playwright, pytest-xdist, cargo-nextest"
metadata:
  source: iuliandita/skills
  date_added: "2026-04-02"
  effort: high
  argument_hint: "[scope-or-file]"
---

# Testing: Write Tests That Catch Real Bugs

The goal is tests that catch regressions, document behavior, and run fast in CI - not tests that exist to inflate coverage numbers.

**Target versions**: see `references/versions.md` (verified per the receipt date
in that file). Do not restate version numbers here.

## When to use

- Writing unit, integration, E2E, accessibility, visual regression, or performance tests
- Debugging flaky or failing tests
- Choosing the smallest test set that protects a change
- Designing fixtures, factories, and test data
- Choosing or migrating test frameworks, and setting up test runners, sharding, and coverage gates in CI

## When NOT to use

- Profiling and optimizing an identified application bottleneck - use **debug-triage**.
- Broker acknowledgement, redelivery, dead-letter, or replay semantics - use **backend-api**.
- Reviewing existing test quality or correctness as part of a code review - use **code-review**
- Security-specific testing (penetration testing, OWASP checks) - use **security-audit**
- Cleaning up verbose/sloppy test code that works - use **code-simplification**
- Pipeline structure around the test jobs, including pipeline-integrated load tests - use **ci-cd**
- Database testing at the engine level - use **databases**; transactions, fixtures, and test data in application tests stay here
- AI/ML model evaluation or LLM output scoring - use **llm-app-development**; writing prompts - use **prompt-generator**
- Infrastructure or configuration validation outside tests - use **terraform**, **ansible**, or **kubernetes**; cluster-level chaos and load testing - use **kubernetes**
- Ad-hoc web browsing or scraping outside of tests - use the host's browsing tools

---

## Proportionality

Size the suite to the change. This overrides any urge to test every function or to chase a count.

- One test per behavior, plus the realistic failure modes (bad input, boundary, error path). Distinct inputs of one behavior are one parametrized test.
- Skip tests for glue, wiring, config, getters, and behavior the framework or type system already guarantees.
- Past ~5 new tests, or when the tests are longer than the code under test, state why each earns its place or cut.
- Bug fix: one regression test that fails before the fix. Not a suite.
- Prefer the fewest tests that would fail if the behavior broke.
- Coverage is never a reason to add a test.

---

## AI Self-Check

AI tools consistently produce the same testing mistakes. **Before returning any generated test code, verify against this list:**

- [ ] Tests assert behavior, not implementation - no testing private methods or internal state
- [ ] Each test has exactly one reason to fail (single assertion concept, not single `assert` call)
- [ ] Test count is proportional to the change (see Proportionality)
- [ ] Test names describe the scenario and expected outcome, not the method name
- [ ] Mocks/stubs are scoped to the test - no shared mutable mock state across tests
- [ ] No hardcoded ports, paths, or timestamps that break on other machines or in CI
- [ ] Async tests properly await all promises/futures - no fire-and-forget assertions
- [ ] Test data is isolated - each test creates its own state, no dependency on test execution order
- [ ] Cleanup happens even when assertions fail (use `afterEach`/`teardown`/`t.Cleanup`/`Drop`)
- [ ] No `sleep()` or fixed delays for async waits - use polling, retries, or event-based waits
- [ ] Any coverage gate added or changed follows Coverage gates: no-regression or patch coverage, no new absolute threshold
- [ ] Snapshot tests have been reviewed manually before committing (blind `--update` is a bug factory)
- [ ] E2E selectors use role or accessible name first, `data-testid` as a last resort - not CSS classes or DOM structure
- [ ] **Runner APIs current**: pytest, Vitest, Jest, Playwright, and Testing Library examples match current runner behavior
- [ ] **Flake source identified**: retries are not used to hide nondeterminism without diagnosis
- [ ] Cross-cutting agent hygiene applied - see `references/agent-hygiene.md`

---

## Workflow

Copy this checklist and track progress:
- [ ] Step 1: Scope and existing framework identified
- [ ] Step 2: Test layer chosen
- [ ] Step 3: Test written (bug fix: the regression test from Proportionality)
- [ ] Step 4: Affected checks pass; a new test that fails for an unrelated reason is fixed via Step 3

### Step 1: Determine scope

Based on context:
- **New feature** -> test the behaviors that matter, alongside or after the code; not every function
- **Bug fix** -> write the regression test first (see Proportionality), then fix
- **Existing untested code** -> prioritize critical paths, not 100% coverage
- **Test infrastructure** -> set up runners, CI config, coverage gates

Identify the project's existing test framework from config files (`vitest.config.ts`, `jest.config.*`, `pyproject.toml`, `Cargo.toml`, `*_test.go`, `playwright.config.ts`). Match it. Don't introduce a second test runner without a reason.

### Step 2: Choose the test layer

Push each check to the cheapest layer that would still catch the failure; do not write tests to fill the layers. Unit tests fit pure logic and state machines; integration tests fit API handlers, queries, and service boundaries with real dependencies; E2E fits critical user flows only. Add accessibility checks for the user-facing pages or components the change touches, visual checks after style changes, and performance tests before releases or after architecture changes.

### Step 3: Write the test

Structure each test as Arrange-Act-Assert (or Given-When-Then). Name it for the scenario and outcome:
`it("returns 401 when token is expired")`, not `test_calculate_total`.

### Step 4: Validate

- Run checks appropriate to the changed behavior and every required repository gate. Run the
  full suite when required or when the affected surface warrants it. Repeat or broaden passing
  checks only for new changes, failures, or unresolved concerns.
- If a new test fails for a reason other than the behavior under test, fix the test or fixture and return to Step 3
- Check coverage delta as a signal for missed behavior, not a target (see Proportionality)
- Run in CI if possible

---

## TDD Workflow

Optional. Use red-green for a bug fix's regression test (see Proportionality) and for non-trivial logic where the behavior is well-defined upfront; confirm the test fails for the right reason before writing the fix. It does not mean no code without a test or a test for every function. Skip it for UI layout, prototyping, and undocumented APIs.

---

## Mocking Strategy

Mock at boundaries, not everywhere. Over-mocking produces tests that pass while the real code is broken.

- **Mock**: external APIs (HTTP, gRPC), third-party SDKs, time and random values, the database when unit testing, the file system when real files are impractical.
- **Do not mock**: the module under test, your own pure functions, data transformations, simple utilities, standard library functions.

**Prefer fakes over mocks when possible.** An in-memory database implementation tests more real behavior than a mock that returns canned responses.

**Injectable clock for TTL/time-dependent tests** - pass a clock dependency (`isExpired(createdAt, ttlMs, clock = Date.now)`) rather than calling `Date.now()` or `time.Now()` directly, and advance it in the test without sleeping.

For cached fetches, cover the observable paths (one parametrized or sequential test when they share setup):
- Cache miss: the HTTP boundary is called once and the returned value is cached.
- Cache hit: the cached value is returned and the HTTP boundary is not called.
- TTL expiry: advance an injected or fake clock, then assert one refresh instead of sleeping.

Read `references/language-patterns.md` for language-specific mocking idioms (Vitest `vi.mock`, Jest `jest.mock`, pytest `monkeypatch`, Go interfaces, Rust trait objects).

---

## Test Data and Fixtures

- **Isolate per test.** Shared mutable fixtures cause order-dependent failures.
- **Use builders/factories** with sensible defaults and per-test overrides (`buildUser({ email })`) over raw object literals.
- **Database fixtures**: use transactions that roll back after each test (pytest `db` fixture, Jest `beforeEach` with rollback). Seeded test databases beat shared staging data.
- **File fixtures**: use temp directories (`tmp_path` in pytest, `os.MkdirTemp` in Go, `tempfile` in Rust). Clean up in teardown.

---

## Accessibility Testing

Automated scans catch mechanical WCAG violations (missing alt text, broken ARIA, contrast ratios). They do not replace manual testing.

Use `@axe-core/playwright` (if missing, add it as a dev dependency with the repo's package manager) - run `new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze()` and assert zero violations. Scope axe scans to the pages or components the change touches, not the whole app on every change. Exclude known issues with `.exclude()` and track them as tech debt, not permanent exceptions.

Own repeatable accessibility regression checks here; use **ui-build** to repair interaction design and semantics. Record manual keyboard and screen-reader coverage separately from automated scan results.

Read `references/e2e-accessibility.md` for Playwright E2E patterns, visual regression setup, and CI accessibility gates.

---

## Performance Testing

**Micro-benchmarks**: `func BenchmarkX(b *testing.B)` (Go), `cargo bench` with criterion (the project's `Cargo.toml` version or the current registry release), `vitest bench` (or `tinybench` outside Vitest), `pytest-benchmark` (or `timeit` for a one-off).

**Load tests (k6)**: read `references/load-testing.md` for the k6 detection step and the starter script with thresholds.

Don't run load tests against production without explicit approval. Don't run them in CI unless you have dedicated infrastructure for it.

---

## CI Integration

### Test parallelization

Split fast unit tests from integration, browser, and performance suites. Shard or parallelize only
after isolating shared state, ports, databases, and clocks.

- **Vitest/Jest**: built-in worker parallelism.
- **Playwright**: `--shard=1/4` for splitting across CI runners. `--workers=4` for parallel within a runner.
- **pytest**: `pytest-xdist` with `-n auto`.
- **Go**: `go test -parallel N` per package, `-p N` for package-level parallelism.
- **Rust**: `cargo nextest run` for per-test process isolation (`cargo nextest --version >/dev/null 2>&1 || echo "cargo-nextest missing: cargo install cargo-nextest"`).

### Flaky test management

Fix or quarantine immediately.

1. **Identify**: track test stability over time (many CI systems have a flaky test dashboard)
2. **Quarantine**: tag the test (for example `@flaky`) and run the tagged tests in a separate job
   that does not block merges. Do not `skip` it: a skipped test runs nowhere. Next to the tag,
   name a tracking issue or an owner for each quarantined test, so a search for the tag lists
   every quarantined test and who owns it.
3. **Fix root causes** - common culprits by framework:
   - **Playwright/Cypress**: race conditions on navigation or animation. Use `waitForLoadState`,
     `waitForSelector`, or Playwright's auto-waiting. Avoid `page.waitForTimeout`. Stub network
     requests to eliminate backend variability. Create a fresh browser context per test so cookies,
     storage, and service workers cannot leak between cases. Headless mode (CI) has different rendering
     timing than headed. Reproduce with the same headless browser, OS image, viewport,
     fonts, and worker count as CI first; compare `--headed` only to isolate rendering differences. Check CPU, memory, and worker contention on
     the CI runner before changing timeouts.
   - **Vitest/Jest**: shared module state between test files. Use `--pool forks` (Vitest) or
     `--runInBand` (Jest) to isolate. Check for leaked timers (`vi.useFakeTimers` not restored).
   - **pytest**: database state leaking between tests. Use `@pytest.mark.usefixtures("db")`
     with transactional rollback. Check for global state mutation in fixtures.
   - **Go**: `t.Parallel()` tests sharing package-level state. Use `t.Cleanup` for teardown.
     Check for goroutine leaks with `goleak`.
4. **Retry with caution**: `--retries 2` (Playwright) or `--reruns 2` (pytest-rerunfailures) is a bandaid, not a fix

### Coverage gates

Same position as **ci-cd**. A gate is a guard rail, not a goal (see Proportionality).

- **No gate today**: do not introduce one for a small change.
- **Adding a gate to an existing project**: use a no-regression gate (fail when coverage drops
  below the base branch's baseline) or a patch-coverage floor (changed lines must meet a floor).
  Do not add an absolute overall threshold.
- **Project already enforces an absolute threshold**: keep its number; do not raise or lower it
  unasked. Example for a project that already gates at 80% lines:
  `vitest --coverage --coverage.thresholds.lines=80`, `pytest --cov --cov-fail-under=80` (needs `pytest-cov`), or
  `go test -coverprofile` + threshold script.

---

## Reference Files

- `references/language-patterns.md` - patterns for JS/TS (Vitest, Jest), Python (pytest), Go, and Rust: mocking, table-driven tests, async, snapshots, and framework idioms
- `references/e2e-accessibility.md` - Playwright E2E, visual regression, accessibility patterns, and CI integration for browser tests
- `references/load-testing.md` - k6 detection and starter script with thresholds

---

## Output Contract

Follow `references/output-contract.md` to analyze, review, audit, or improve existing content;
write new tests and answer questions without it. Path: `docs/local/audits/testing/<YYYY-MM-DD>-<slug>.md`.

---

## Rules

- **Don't test the framework.** Testing that React renders a div, or that Express routes to a
  handler, is testing someone else's code. Test YOUR logic.
- **No test bloat.** Near-duplicate tests of one behavior, tests that restate the implementation,
  and over-mocked tests. See Proportionality.
