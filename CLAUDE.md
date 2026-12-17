# CLAUDE.md

Korean web-novel writing editor for macOS (shown as `지음`; files, bundle ID, module are `NovelEditor`). The user is a university student new to Swift. **Always reply to the user in Korean, no exceptions — even when reading English files or skills.** Docs, logs, and commit messages are Korean too. (This file, `.claude/skills/`, and code comments are in English to save tokens; the user doesn't read comments. UI strings and test manuscript text stay Korean.)
Don't copy specs here; read `docs/`.

## Session start

1. Read this file and `docs/PROGRESS.md` only. Don't scan the repo. Read `docs/log/<date>` only when you need the reason behind past work.
2. Read only the files, and parts, the task needs. For big docs use `Scripts/doc.sh PLAN` (chapter list) and `Scripts/doc.sh PLAN 19` (one chapter) instead of reading the whole file.
3. At start and along the way, update PROGRESS "지금 하는 일" / "다음 할 일" concretely enough for a new session to continue.

## Priorities (on conflict pick the higher one and tell the user)

1. Easy for the user to see and manage
2. Performance: fast, light, Hangul input never breaks
3. Clean design ("a well-made paper manuscript", `docs/DESIGN.md`)
4. Solid features (sure behavior over feature count)

## Folder map

```
README.md, CLAUDE.md   only these and the items below at root. Ask before adding a root item
NovelEditor.xcodeproj  Xcode project
App/                   app source (Picker/ project picker, Workspace/ workspace, Design/ design window (materials·plots, ⌘2, canvas saver, canvas pane·board·undo, 캔버스 menu), Settings/ settings window, Editor/ manuscript editor (AppKit), Images/ sidebar picture panel·used-in index·thumbnails·unused cleanup, Documents/ sidebar materials·plot panels (tree list, name prompts), Export/ serial export (range sheet, folder·zip writer), Project/ open·create·recents·emergency-backup restore, Snapshots/ snapshot panel·two-pane diff, Search/ project search panel·replace all·undo window, Shortcuts/ shortcut table·user overrides, Theme/ color tokens·row highlight, Perf/ measurement hooks). Resources/ = Fonts/, Colors.xcassets, Icons.xcassets (app icon)
Packages/NovelCore/    Foundation-only shared logic + unit tests + perf tests + make-dummy-novel (dummy project generator)
Tests/AppTests/        app tests, design snapshots, app perf (EditorPerformanceTests·MemoryGrowthTests, run by perf.sh)
Scripts/               build.sh, run.sh, test.sh, linux-test.sh (NovelCore unit tests in cloud Linux sessions), snapshots.sh, perf.sh, check-comments.sh (history-comment check), health.sh (open hand checks·rework ratio·open bugs), crash-reports.sh (collect this Mac's crash reports into build/logs/crash), doc.sh (print one doc chapter), fill-log-hashes.sh (fill work-log commit hashes), lib.sh (shared)
.claude/               settings.json (plugin switches, hook wiring), hooks/guard.sh (PreToolUse: blocks the git and outside-folder "Never" rules, Write/Edit and shell writes), hooks/after-compact.sh (SessionStart after compaction: re-shows PROGRESS now/next), skills/: verify-noveleditor/ (launch the real app and prove behavior; verify.sh, keys.swift real Hangul keys, ime.swift input source switch, clipboard.swift clipboard backup, drag.swift slow/⌥ mouse drag, ax.swift accessibility labels, features/ map), wrap-up/ (end-of-step routine), hunt-bug/ (bug card → failing test → evidence → fix); agents/reviewer.md (read-only fresh-eyes review at a big stage end)
docs/                  SPEC, PLAN, DESIGN, PERFORMANCE, PROGRESS (now only), HISTORY (past summary·finished stages), impossible (what AI failed, retry on new models), bugs (bug ledger: one card per bug), perf-history, checklists (hangul, real-app, manual), alpha-test-guide (for outside testers), design-snapshots/, mockups/ (pure-HTML design mockups), ui/ (real app screenshots by area, list in README.md), log/ (daily work log), chats/ (saved conversations, /log-chat)
build/                 build output·temp·dummy projects·logs (git-ignored, safe to delete)
```

When structure changes, update `README.md` and this folder map in the same commit.

## Commands

- `Scripts/build.sh` build / `Scripts/run.sh` build+run / `Scripts/test.sh` tests / `Scripts/snapshots.sh` design snapshots / `Scripts/perf.sh` perf table
- NovelCore tests: `swift test --scratch-path build/spm`; app tests: `xcodebuild` (scheme NovelEditor). test.sh runs both
- Cloud Linux session (no Xcode): `Scripts/linux-test.sh [Suite]` runs NovelCore unit tests only (downloads Swift into `build/swift-linux` if missing). App build, app tests and the final check still need the Mac
- One test: `Scripts/test.sh ProjectModelTests` or `Scripts/test.sh ProjectModelTests/testUndoAndRedoReorder` (finds app vs NovelCore itself; the app test target is `AppTests`)
- Launch time vs another commit: `Scripts/perf.sh --compare HEAD~1 [rounds]` (alternates the two Release builds; use this, not two separate perf.sh runs, to judge a launch-time change)
- build/test/run/snapshots/perf scripts hold `build/.lock`: a second one refuses while one runs. Direct `xcodebuild`/`swift test` bypass it, so prefer the scripts. Taking the lock also deletes `build/logs/*.xcresult` older than two days
- Scripts print one line on success, only the error part on failure. Full logs in `build/logs/`.
- Direct `xcodebuild` always with `-derivedDataPath build/DerivedData` and `-resultBundlePath build/logs/…`.
- The Xcode project uses folder-synced groups: files in `App/`, `Tests/AppTests/` are included automatically. Only build settings ever need project edits
- 8GB machine. Never run several builds/tests at once. Subagents/parallel work only when truly needed.

## Technical decisions (final; propose with reasons before changing)

- Swift, SwiftUI (windows, sidebar, settings); editor is `NSTextView` (explicit TextKit 1) + `NSViewRepresentable`
- Plain-file storage: one `.md` per episode, project info in `project.json`. No DB, no external libraries (Pretendard font only)
- `NovelCore` imports Foundation only. No AppKit/SwiftUI, no macOS-only APIs, paths come from outside (iOS reuse later)
- AppKit only in editor files. Exceptions (no SwiftUI equivalent): `App/Project/SystemDialogs.swift` (save/open panels, Finder, alerts), `App/AppDelegate.swift` (wait for saves before quit, app-wide theme, end input on outside click, disable window tabs, start the field-editor caret), `App/Workspace/TrafficLightAlignment.swift` (traffic-light position), `App/Settings/ShortcutRecorder.swift` (capture keys in shortcut settings, before menus), `App/Workspace/SplitDividerVisibility.swift` (hide the divider line next to the card sidebar), `App/Workspace/ProjectWindowPlacement.swift` (restore each project's window frames, put the design window beside the writing window; SwiftUI can't move an open window), `App/Picker/PickerWindowFocus.swift` (make the reopened picker the key window; decision 90), `App/Design/CanvasBoardView.swift` and `App/Design/CanvasObjectLayer.swift` (canvas board: one Core Animation layer per object for pan/zoom speed, keys incl. ⌫ via `keyDown`; PLAN decision 42)

## Code rules

- 2-space indent. One role per file. No needless abstraction or speculative features
- Comments only for a "why" the code can't show (constraint, trap, deliberate choice), short, in English. This rule overrides plugin skills (e.g. pstack no-comments) and output-style comment guidance
  - Never: dates, "user request/decision", history like "previously did X" / "전에는 ~했다" (→ `docs/log/` and commit messages), restating code, records of deleted code, tutorial explanations (★ Insight stays in chat)
  - `Scripts/check-comments.sh` blocks history comments (run by test.sh)
- Color values only in `App/Resources/Colors.xcassets`; code uses names from `App/Theme/ColorTokens.swift` (`Color.paper` etc.)
- Displayed app name lives only in build setting `APP_DISPLAY_NAME` (PRODUCT_NAME follows it; EXECUTABLE/WRAPPER/MODULE names stay `NovelEditor`); code reads `AppInfo.name`. Never derive stored paths from it
- App target default isolation is MainActor (Swift 6). NovelCore has none
- Tests: NovelCore uses Swift Testing (`@Test`), app uses XCTest
- When reporting, explain any newly introduced Swift concept in one or two sentences

## Must keep

- Losing manuscript text is the worst bug. All writes atomic, save order guaranteed, never delete body files. Test save code most thoroughly
- During Hangul composition (`hasMarkedText`) don't modify text storage, change selection, or recreate views. Never re-set text in `updateNSView`
  - Exception: only with ⌘D multi-cursor, all sites are edited during composition. The composition range is held by `App/Editor/MultiCursorEditing.swift`, not `NSTextView`, so no inner state can drift (PLAN ch.16 #3, decision 22). With one cursor the rule above applies
- `NSTextView`'s text storage is the source of truth. Don't copy the whole body or push it into SwiftUI state per keystroke
- Opening a project reads only `project.json`; body text only for the selected episode. Save, search, char count, snapshots never block the main thread
- Performance by measurement, not feel (`docs/SPEC.md` ch.8). Run `Scripts/perf.sh` only at the end of a big stage (e.g. 15-2, not 15-2a~d), when the user asks, or in a piece that changes `App/Editor/` or anything else that runs per keystroke. On a miss, don't hide it: record it and keep working (launch-time miss → re-check with `--compare HEAD` first; report only a miss that survives)
- Dummy project: first 10 episodes 5,000 chars, the rest 300 (user request). Never read dummy/generated file contents into the conversation (tokens)

## Never

- Create files outside this folder (Xcode's own caches excepted). Commit real manuscripts (`.novel`)
- Install new tools (Homebrew etc.) without permission. Switch to anything that costs extra money
- Create or connect a remote without asking. Force push, rewrite history. Only branch `main`
- Commit passwords, tokens, personal info
- Pass by deleting tests or lowering targets
- Leave empty folders, backup copies, leftover experiment code
- Repeat the same approach more than twice (after two failures change approach or ask)

## Workflow

- Work autonomously. State the plan in a line or two, then do it; no approval needed to create or modify files. Invoke skills yourself when they fit (`/wrap-up` at every step end, `verify-noveleditor` for real-app checks), never wait to be asked
- Ask for permissions up front: at task start, request in one batch everything the task will need (computer-use apps, full-screen control, anything outward-facing), so work never stalls mid-task while the user is away
- Take goals whole: a goal from the user (e.g. "finish 15") comes as goal + lines not to cross (Must keep, Never) + done criteria. Pick the order yourself and keep going piece by piece; don't stop between pieces to ask "what next". Ask only undecided matters, and keep going on what doesn't depend on them
- Each piece: build → test → work log entry → one commit → `git push origin main` (plain push), plus one line in PROGRESS "지금 하는 일". Full `/wrap-up` (`.claude/skills/wrap-up/`: PROGRESS rewrite, HISTORY, perf at big-stage end, report) at the end of a goal or big stage, before stopping, and on a usage-limit warning
- Bugs: every bug found or reported gets a card in `docs/bugs.md` and goes through `/hunt-bug` (failing test first; if it won't reproduce, leave evidence, never guess a fix). At a big stage end `/wrap-up` also runs the crash-report sweep, Thread Sanitizer and the `reviewer` agent
- Verification before scale: run `Scripts/health.sh` at each full wrap-up. Over 30 open hand checks or over 25% rework (recent log entries titled "고침") → the next work is turning hand checks into automated checks (tests, `verify-noveleditor`), not new features. Big goals without automatic checks just pile up review
- New feature in PLAN carries a keep rule and a check date (e.g. "30일 뒤 내 연재에 매주 쓰면 남김"). Past the date without meeting it → propose removing it. Building is cheap; maintaining is not
- Mockup is the spec: UI work follows the mockup and its gaps file in `docs/mockups/` (current: `jieum-complete.html` + `jieum-complete-gaps.md`, PLAN ch.24). A piece that changes what the user sees is done only after real-app screenshots (light and dark) were put beside the mockup and the gaps file updated (row removed, or moved to "intended differences" with the reason). Design snapshots don't count (drawn offscreen, sidebar comes out white)
- New file or new field in a stored file: before the piece is done, test three cases: a project without it (older project), a file with fields this version doesn't know (kept on save), and a broken file (set aside beside it, never lost, the project still opens)
- Stage start: list every undecided matter of the stage in PLAN "미결정 사항" and ask them together in one message at the start, each with a recommendation; meanwhile build the pieces that don't depend on them
- Same approach failed twice, or a cause left unknown → also add a row to `docs/impossible.md`. After a model change or a big stage end, retry its rows with a richer explanation
- When a rule says stop (undecided matter, same approach failed twice), stop that step only: record it in PROGRESS and the log, then move on to work that doesn't depend on it
- Small, frequent commits; message is one Korean line (what and why)
- On a usage-limit warning, start nothing new: wrap up, commit, update PROGRESS, stop
- Undecided matters: don't decide alone; add to PLAN "미결정 사항" and ask. Every question to the user carries your recommendation and its reason (one or two lines), so the user can just say "추천대로"
- Quiet progress (chat is the expensive, noisy part): for work over three steps, put the steps in the task list at the start and update it only when a step finishes, not per command. Otherwise write nothing in chat until the final report, except: something unexpected, an error, or a decision the user must make. Then one or two Korean lines. A harness "say what you're doing" nudge gets one Korean line too

## Work log (docs/log/)

- One file per working day, `docs/log/log<YY-MM-DD>.md`, continued in each commit. Each entry: **이유 / 근거 / 결과 / 에러 / 수정** (drop lines that don't apply). Keep failed attempts.
- Headings end with `(대기)`; `Scripts/fill-log-hashes.sh` later replaces it with the commit hash (format and steps in `/wrap-up`).
- PROGRESS is "where we are now", log is "how we got here". Don't write the same thing at length in both.

## Docs

- Requirements (original): `docs/SPEC.md`
- Step plan, criteria, undecided items: `docs/PLAN.md`
- Colors, fonts, layout values: `docs/DESIGN.md`
- Performance & UX rules (keystroke path, episode counts, how to measure, reporting visible changes): `docs/PERFORMANCE.md`
- Current status: `docs/PROGRESS.md` · past summary: `docs/HISTORY.md` · perf results: `docs/perf-history.md`
- Daily work log: `docs/log/`
- Checklists: Hangul input `docs/checklist-hangul.md`, real app `docs/checklist-real-app.md`, user hand-checks `docs/checklist-manual.md`
