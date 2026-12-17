---
name: wrap-up
description: Finish NovelEditor work — light close after each piece (test, log entry, commit, push) and full close at the end of a goal or big stage (PROGRESS rewrite, HISTORY, perf, health check, report). Use at the end of every piece/fix/experiment (CLAUDE.md "Workflow"), when the user says 마무리/커밋/정리해줘, or before stopping on a usage-limit warning.
---

# Wrap up a step

Two sizes (CLAUDE.md "Workflow"):
- **Light** (a piece inside a goal): steps 1–4, one line in PROGRESS "지금 하는 일", 6. No chat report; go straight to the next piece.
- **Full** (end of a goal or big stage, before stopping, usage-limit warning): every step below.

All files you write here (log, PROGRESS, commit message) are in **Korean**. Keep each step's output short; scripts already print one-line summaries (full logs in `build/logs/`).

## 1. See what changed

`git status --short` and `git diff --stat`. Decide the kind:
- **code** — anything in `App/`, `Packages/NovelCore/`, `Tests/`
- **docs/scripts only** — `docs/`, `Scripts/`, `.claude/`, `README.md`, `CLAUDE.md`

## 2. Verify

- code: `Scripts/test.sh` (runs the comment check, NovelCore + app tests, iOS build of NovelCore). On failure: fix, don't delete tests or lower targets. Same approach failing twice → change approach or ask.
- bug fix: the new test must first fail on the pre-fix code (run it before the fix, or `git stash` the fix and run `Scripts/test.sh <Name>`). Put that failure in the log's **근거**. If it passes before the fix, it doesn't reproduce the bug: say so in **에러** and change the test before claiming the fix.
- A test that fails once and passes on rerun is flaky, not passing. Card it in `docs/bugs.md` (`/hunt-bug`), look for a fixed-time wait (`Task.sleep`, timeouts) as the cause, and try `REPEAT=50 Scripts/test.sh <Name>`. Move the card to "고친 버그" in the commit that fixes it.
- Found a bug along the way that this piece doesn't fix: card it in `docs/bugs.md` before committing, so it isn't lost in the log.
- Changed what the user sees: take real-app screenshots (light and dark) with `verify-noveleditor`, put them beside the mockup in `docs/mockups/`, and update its gaps file. Not done until that file is updated (CLAUDE.md "Workflow").
- New file or new stored field: the three tests (older project without it, unknown fields kept, broken file set aside) exist and pass.
- `Scripts/perf.sh` only when this step finishes a big stage (e.g. 15-2, not 15-2a~d), the user asked, or this piece changed `App/Editor/` or anything else on the keystroke path. Small steps: build + test only, and say "성능 측정은 단계 끝에" in the report. A miss never stops work: launch-time miss → rerun `Scripts/perf.sh --compare HEAD` to rule out machine load; record what remains in perf-history and PROGRESS, report it in one line, and continue.
- **Big stage end only** (same trigger as perf.sh, never per piece), one at a time with the app closed:
  1. `Scripts/crash-reports.sh 14`: any report → a card in `docs/bugs.md`.
  2. Thread Sanitizer on NovelCore: `swift test --package-path Packages/NovelCore --scratch-path build/spm-tsan --sanitize=thread --skip AtomicFileCrashTests` (its exit tests run a child process that TSan aborts with SIGABRT, not a race; log to `build/logs/core-tsan.log`). If the stage touched `Task`/actors, `deinit`, `@unchecked Sendable`/`nonisolated(unsafe)` or AppKit callbacks in `App/`, also the app tests: `xcodebuild test -project NovelEditor.xcodeproj -scheme NovelEditor -destination platform=macOS -derivedDataPath build/DerivedData -resultBundlePath build/logs/app-tsan.xcresult -enableThreadSanitizer YES`. TSan uses 5–10× memory: nothing else running. Each report → a card.
  3. Fresh-eyes review: `git diff <stage start>..HEAD -- App Packages Tests > build/review/stage.diff`, then the `reviewer` agent (`.claude/agents/reviewer.md`) with the PLAN chapter. Fix confirmed (확실) findings or card them; don't act on style.
- docs/scripts only: `Scripts/check-comments.sh` if scripts changed; otherwise nothing. Say in the report that tests were skipped and why.
- Never run two builds/tests at once (8GB machine).

## 3. Clean up

No empty folders, backup copies, leftover experiment code, debug prints. `build/` is disposable and git-ignored. If folder structure changed, update the folder map in both `README.md` and `CLAUDE.md` in this same commit.

## 4. Work log — `docs/log/log<YY-MM-DD>.md`

1. First run `Scripts/fill-log-hashes.sh`: it replaces earlier `(대기)` headings with their commit hash, so those fixes ride along in this commit (no separate hash commit).
2. Create today's file if missing, first line `# YYYY-MM-DD 작업 기록`.
3. Append one entry. Heading ends with ` (대기)` — the hash is filled by the next run of step 4.1:

```markdown
## <무엇을 했나, 한 줄> (대기)

- **이유**: 왜 했나(사용자 말은 따옴표로)
- **근거**: 무엇을 보고 정했나(SPEC·PLAN 장, 측정값, 조사 결과)
- **결과**: 무엇이 바뀌었나, 테스트·측정 수치
- **에러**: 빌드·테스트 실패, 효과 없던 시도(지우지 않는다)
- **수정**: 어떻게 고쳤나
```

Drop lines that don't apply. Don't repeat what PROGRESS says.

An entry that fixes something already reported as done has "고침" in its heading: `Scripts/health.sh` counts these as rework.

## 5. PROGRESS and friends

- `docs/PROGRESS.md`: rewrite "지금 하는 일" / "다음 할 일" so a fresh session can continue from them alone; update "지금 상태" lines that changed; fix "알려진 문제" (remove fixed items; bugs live in `docs/bugs.md`, PROGRESS only points to open cards that block the next work). Add one row at the top of "최근 끝낸 일" and move the 6th-oldest row to the top of "날짜별" in `docs/HISTORY.md`. Keep PROGRESS small — it is read every session.
- Finished a stage → add a row to "끝난 단계" in `docs/HISTORY.md`.
- Ran perf.sh → add a dated note to `docs/perf-history.md` (update its table only if values changed) and the one-line summary in PROGRESS "지금 상태".
- User hand-checks to do → `docs/checklist-manual.md`.

## 6. Commit (once)

```bash
git add -A && git commit -m "<한국어 한 줄: 무엇을 왜>" -m "Co-Authored-By: <attribution line from the system reminder>"
```

Branch is `main`. Then `git push origin main` (plain push, never force). If the push fails, report it and keep working.

## 7. End of the day

When the user ends the session or the day, if `Scripts/fill-log-hashes.sh` would still fill something (the last entry's `(대기)`), run it and commit once: `작업 기록 해시 채움`.

## 8. Report (Korean), then continue (full close only)

Run `Scripts/health.sh` and put its line in the report. If it flags, the next work is automating hand checks (CLAUDE.md "Verification before scale"); say so.

If something was left as "same approach failed twice" or "cause unknown", make sure it has a row in `docs/impossible.md` and an open card in `docs/bugs.md`. Put the open card count in the report (`Scripts/health.sh` prints it).

Short: what changed, test/perf one-liners (or why skipped), commit hash, what's next. Explain any new Swift concept in one or two sentences.

Hand checks: `Scripts/health.sh` gives the open count. Then pick up to 3 that take under 5 minutes — first ones this step touched, then the oldest sections — and list each with its section name. When the user says one is done, delete it (and its section once empty) and note `손 확인 끝: <묶음>` in the log, as the file's header says.

Then continue with the next step from PROGRESS "다음 할 일" without waiting (CLAUDE.md "Workflow").
