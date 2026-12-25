# Phase 1 lock gaps Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close six gaps in the lock test without adding features or restyling.

**Architecture:** Decisions live in GusKit as pure, tested functions. App/Gus only applies them. One shared cleanup function restores apps and clears the clipboard from every ending path, including the watchdog.

**Tech Stack:** Swift 6, AppKit, WebKit, LocalAuthentication, Security (`SessionGetInfo`), Swift Testing. No third-party code.

**Spec:** the owner's brief of 24 December 2026, `Product/Gus product and brand plan.md`, `Product/Escape tests.md`

## Global Constraints

- Never launch Gus or start a visit. Never run `pmset displaysleepnow` from this session.
- Every debug build ends a visit after 120 s whatever fails. Release has no trace of that limit.
- Touch ID falls back to the Mac password. A completed restart or logout always ends a visit.
- Public APIs only. No settings changes, admin rights or Accessibility permission.
- macOS 15 minimum. Local commits only.
- The clipboard's contents never reach disk or the log.

## What the probes showed (MacBookAir10,1, macOS 27.4, 24 December 2026)

| Question | Result |
|---|---|
| Is there a login session ID? | Yes. `SessionGetInfo` returned 100020, the same as launchd's `asid` for this GUI login. Apple's header says each successful login typically creates a separate session. A change after logout is not tested yet. |
| Does `NSRunningApplication.hide()` work? | Ordinary apps: yes, and `unhide()` works from another process too. **Background (accessory) apps: no, the window stays on screen.** The return value is `false` even when it works. |
| What does WebKit send to loopback with no block? | Pages, frames, redirects, images, scripts, CSS, fetch, workers, beacons, EventSource, WebSocket, WebRTC |
| What still gets through a content rule list? | WebRTC (TURN over TCP) and `preconnect`, which opens a connection but sends nothing |
| Does WebKit normalise odd addresses? | Yes: `127.1` and `2130706433` arrive as `127.0.0.1` |
| Do plain `http` public pages load? | No (error -1022, App Transport Security). `captive.apple.com` and localhost do load. |
| Does reading the clipboard ask permission? | Apple's docs: yes by default on macOS 15.4+, for reads the user didn't start with a paste |

## Failure modes for fixes 2, 3 and 6

| Component | Failure | Severity | Mitigation | Signal |
|---|---|---|---|---|
| Restart request | Another app cancels after Gus quit | High | Gus refuses to quit during a visit, so the cover never drops | Log: "macOS asked Gus to quit" |
| Restart request | macOS kills Gus anyway | Low | Boot ID and login session ID both must match to recover | Log: "Discarded" |
| Login session ID | Can't be read | High | Don't start a visit; discard on recovery | Log: "Did not start" |
| Saved app list | Gus dies between saving and hiding | Low | Save first, then hide; `unhide()` on a visible app does nothing | none needed |
| Saved app list | Process ID reused by another app | Low | Restore only if process ID and bundle ID both match | none |
| Saved app list | Recovery adds apps the guest opened | Medium | The list is fixed at the first start and never grows | unit test |
| Stuck Gus | Killed at 2 minutes, so its own cleanup never runs | High | The watchdog runs the same cleanup | Log: failsafe line |
| Watchdog | Dies before Gus | Medium | The next launch of Gus runs the cleanup; the in-app 2-minute limit is separate | Log: "Discarded" |
| Fourth crash | Restoring apps would show them to the guest | High | Leave them hidden, sleep the display, restore when Gus is next opened | Log: "gave up" |
| `pmset` | Fails, or the relaunch wakes the display | Medium | Reopening never waits for it | Log line; hands-on G1 |
| Display sleep | Fires after a normal end | Medium | Only `.recover` and `.giveUp` sleep the display | unit test |

```
Gus dies in a visit -> watchdog
  |- same boot, same login, < 3 reopens  -> sleep display + reopen
  |- same boot, same login, 3 reopens    -> sleep display, clear clipboard, keep apps hidden
  |- ended or past 2 minutes (debug)     -> restore apps, clear clipboard, display stays on
  `- other boot or other login           -> delete the record only
```

Rollback: each fix is its own commit, so `git revert` undoes one without the others.

## Review Focus

- Clipboard permission refused: the clipboard is still cleared, the visit still starts, and the owner is told it can't come back.
- A record written by an older build: decoding fails safely and no visit is recovered.
- `localhost.`, `[::ffff:127.0.0.1]`, `0.0.0.0` and `foo.localhost` are blocked; `localhost.example.com` and `notlocal.com` are not.
- The block list fails to compile: the browser loads nothing rather than loading unprotected.
- An app on the saved list quit during the visit: it is skipped, not relaunched.

---

### Task 1: Build and check without Xcode

**Files:** Create `Scripts/build.sh`. Modify `Scripts/check-release.sh`.

**Interfaces:** Produces `sh Scripts/build.sh Debug|Release <output folder>`, which leaves `<output folder>/Gus.app`.

- [ ] Write `build.sh`: use `xcodebuild` when `xcodebuild -version` works, otherwise `swiftc` (target `<arch>-apple-macosx15.0`, Swift 6, Debug `-D DEBUG -Onone`, Release `-O -wmo`), then an `Info.plist` with the project file's values, `Gus.icns`, and ad-hoc signing. It never opens the app.
- [ ] Point `check-release.sh` at it, running both builds at once.
- [ ] Run `sh Scripts/check-release.sh`. Expected: `PASS: Debug has the 2-minute failsafe; Release has none`
- [ ] Commit.

### Task 2: Login sessions, and refusing to quit (fix 2)

**Files:** Modify `VisitRecord.swift`, `TerminationDecision.swift`, `AppDelegate.swift`, `VisitController.swift`, `Watchdog.swift` and their tests.

**Interfaces:** Produces `LoginSession.current() -> UInt32?`; `VisitRecord.loginSessionID: UInt32`; `RecoveryDecision.decide(record:currentBoot:currentLogin:now:debugLimit:)`; `TerminationDecision.decide(visitActive: Bool)`.

- [ ] Failing tests: a different login in the same boot gives `.discard`; a nil login gives `.discard`; the same login gives `.recover`; `LoginSession.current()` is non-nil and stable; `decide(visitActive: true)` is `.cancel`; `decide(visitActive: false)` is `.allow`.
- [ ] Implement. Delete `endForSystem()`. Keep `QuitReason` only to word the log line. No visit starts if the login session can't be read.
- [ ] `swift test` passes. Commit.

### Task 3: Saved list of hidden apps, and one shared cleanup (fix 3)

**Files:** Create `App/Gus/VisitCleanup.swift`. Modify `VisitRecord.swift`, `VisitController.swift`, `Watchdog.swift`, `AppDelegate.swift` and tests.

**Interfaces:** Produces `HiddenApp { pid: Int32, bundleID: String? }`; `VisitRecord.hiddenApps: [HiddenApp]`; `HiddenApp.toRestore(_ saved: [HiddenApp], running: [HiddenApp]) -> [HiddenApp]`; `RecoveryDecision.giveUp`; `VisitCleanup.run(_ record: VisitRecord, restoreApps: Bool)`.

- [ ] Failing tests: `toRestore` drops an app whose process ID now has another bundle ID, drops one that quit, and never returns an app that wasn't saved; the list survives a save and load; three recoveries gives `.giveUp`; three recoveries past the debug limit gives `.discard`.
- [ ] Implement. `start()` saves the list before hiding. `recover()` hides whatever is visible and leaves the list alone. `end()`, the watchdog's `.discard` and the next launch's `.discard` all call the cleanup. `.giveUp` marks the record ended and keeps it. A record from another boot or login is only deleted.
- [ ] `swift test` passes. Commit.

### Task 4: Clipboard (fix 1)

**Files:** Create `App/GusKit/Sources/GusKit/ClipboardKeeper.swift` and `ClipboardKeeperTests.swift`. Modify `VisitController.swift`, `VisitCleanup.swift`.

**Interfaces:** Produces `@MainActor final class ClipboardKeeper`, `init(_ pasteboard: NSPasteboard)`, `save()`, `clear()`, `restore()`.

- [ ] Failing tests, on `NSPasteboard.withUniqueName()` and never the real clipboard: two items with several types come back identical; `clear()` leaves nothing; guest content is gone after `restore()`; `restore()` with nothing saved leaves it empty; a second `restore()` doesn't bring back the first copy.
- [ ] Implement. `save()` runs before the visit starts, so macOS's permission alert appears before the cover and before the 2-minute clock. `clear()` runs only once the record and watchdog are ready. `restore()` uses `.currentHostOnly`. The watchdog and recovery only clear.
- [ ] `swift test` passes. Commit.

### Task 5: Pages on the owner's Mac (fix 5)

**Files:** Create `LocalAddress.swift` and `LocalAddressTests.swift` in GusKit. Modify `URLPolicy.swift`, `GuestBrowser.swift`, `check-release.sh`.

**Interfaces:** Produces `LocalAddress.isBlocked(host: String) -> Bool` (`inet_aton` and `inet_pton`); `LocalAddress.contentRules: String`; `URLPolicy.decide` gains the host check.

- [ ] Failing tests: every form in Review Focus, plus `127.0.0.2`, `127.1`, `::1`, `printer.local` and `printer.local.`; `192.168.1.1` and `10.0.0.1` stay allowed; Debug allows `localhost:8765` but not `localhost:8766` or `127.0.0.1:8765`; the rules compile in `WKContentRuleListStore`.
- [ ] Implement both layers. The browser waits for the rules before its first load and loads nothing if they fail. The test-page exception sits inside `#if DEBUG`, and `check-release.sh` also fails if Release contains `localhost:8765`.
- [ ] Repeat the hidden web view probe against the built rules: only WebRTC and `preconnect` may reach the server.
- [ ] Commit.

### Task 6: Comparing cover levels (fix 4)

**Files:** Create `AskingLevel.swift` in GusKit with a test. Modify `CoverController.swift`, `VisitController.swift`, `ActivationGuard.swift`, `Screens.swift`.

**Interfaces:** Produces, inside `#if DEBUG`, `AskingLevel: CaseIterable` with raw values 0 (today's), 26 (above the menu bar), 101 (menus) and 999 (just under the guest cover).

- [ ] Failing test: the default is 0 and every level is below the guest cover's 1000.
- [ ] Add a debug-only picker to the Start window. It resets to 0 at every launch.
- [ ] One and five seconds after the box opens, log each on-screen window above level 0 by owner name and level only (`CGWindowListCopyWindowInfo`). One visit at today's level then shows the box's own level, and so the highest safe cover.
- [ ] Correct the guard's log line for background apps: macOS doesn't let Gus hide them.
- [ ] Release keeps level 0. `swift test` passes. Commit.

### Task 7: Sleep the display when Gus dies (fix 6)

**Files:** Modify `VisitRecord.swift`, `Watchdog.swift`, `Screens.swift` and tests.

**Interfaces:** Produces `RecoveryDecision.sleepsDisplay: Bool`.

- [ ] Failing test: true for `.recover` and `.giveUp`; false for `.none` and `.discard`.
- [ ] The watchdog starts `/usr/bin/pmset displaysleepnow` and reopens Gus without waiting for it. A failure is logged and changes nothing else.
- [ ] Start window: "If Gus stops during a visit, it turns the display off and reopens. That only locks your Mac if it asks for a password immediately after the display turns off. Check this in System Settings, Lock Screen."
- [ ] `swift test` passes. Commit.

### Task 8: Checklist, README and review

**Files:** Modify `Product/Escape tests.md`, `README.md`.

- [ ] Add "Do these first" (10 at most, safest first), rows for all six fixes, "save your work first" on anything that could restart the Mac, and the updated threat model and known gaps.
- [ ] Correct the Mac: this one is a MacBookAir10,1 with Touch ID on macOS 27.4. The older build came from an Intel Mac. Make A6 and F3 testable, and add the short section for repeating key tests on a supported Mac with Touch ID.
- [ ] Replace the `xcodebuild` steps with `Scripts/build.sh`, and update the README status line.
- [ ] Run `swift test` and `sh Scripts/check-release.sh`, then the code review. Fix what it finds. Commit and stop.
