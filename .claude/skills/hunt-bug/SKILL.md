---
name: hunt-bug
description: Handle a NovelEditor bug from report to regression test — card in docs/bugs.md, reproduce as a failing test first, collect evidence for intermittent bugs (temporary Logger, repeat until failure, crash reports), hypothesis table, fix. Use when the user reports a bug, a test or verification run finds one, a test flakes, or a "cause unknown" problem shows up.
---

# Hunt a bug

Reply and write docs in Korean. One bug at a time. The ledger is `docs/bugs.md` (card template at its top).

## 1. Card first

Before touching code, add or update a card in `docs/bugs.md` "열린 버그": environment (commit, macOS, input source, where it was seen), steps, expected, actual, how often (N of M tries). Unknown fields stay out; never guess steps. A flaky test is a bug too: card it with the test name.

## 2. Reproduce as a test (red)

Smallest place that shows it, cheapest first:
1. NovelCore unit test (`Scripts/test.sh <Suite>`, or `Scripts/linux-test.sh <Suite>` in a cloud Linux session)
2. App test in `Tests/AppTests/`
3. Real-app scenario in `verify-noveleditor/features/` (only when 1–2 can't show it, e.g. menus, focus, IME)

It must fail on the current code (the `/wrap-up` step 2 rule). Put the failing output in the card's 증거. If it doesn't fail, it isn't the bug yet: note the try in the hypothesis table and go to 3.

## 3. Not reproducible: leave evidence instead of guessing

- **Repeat**: `REPEAT=50 Scripts/test.sh <Name>` stops at the first failure (app tests use `-test-iterations … -run-tests-until-failure`). Never use retry-on-failure: it hides the bug.
- **Crash**: `Scripts/crash-reports.sh` copies this Mac's NovelEditor/xctest `.ips` reports into `build/logs/crash/`. Read the crashing thread's top frames; put the file name in the card.
- **Flight record**: add temporary `Logger` lines (`import os`, subsystem `com.haapy2.NovelEditor`, category = the area) only at the decision points of the suspected path (e.g. "show confirm dialog or not", "move window"). App only; NovelCore stays Foundation-only. Read them with `log show --last 15m --predicate 'subsystem == "com.haapy2.NovelEditor"'`. Then ask the user to try the steps by hand (10 tries) or run the scenario repeatedly. Remove the lines before the fixing commit; keeping any permanently is a decision to ask the user (PLAN "미결정 사항").
- **Hypothesis table** in the card, one row per idea: hypothesis | what we'd see if true | experiment run | result (supported / rejected / undecided). One experiment per row; change one thing at a time.
- Same approach failed twice → stop that bug (CLAUDE.md "Never"), add a row to `docs/impossible.md`, leave the card open with "다음 할 일", move on.

## 4. Fix (green) and lock it in

- Fix the cause the table supports, not the symptom. The test from 2 now passes; run the whole suite once (`Scripts/test.sh`).
- Move the card to "고친 버그" as one row with the regression test name. The work log entry links the card number; its heading contains "고침" only when it fixes something already reported as done (health.sh counts those).
- Same kind of bug likely elsewhere (same API, same pattern)? Grep for it and card each real hit.

## 5. Report

One or two Korean lines: card number, cause, test name, or what evidence is now waiting for the next occurrence.
