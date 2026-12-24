# Gus escape tests · Phase 1 lock test

Build: Debug, from `App/Gus.xcodeproj`. Tested on: macOS 26.7.2, iMac18,2 (Intel, no Touch ID). Date: ________

**Checked by** tells you who checks each row:
- **Auto:** an automatic test checks it (`swift test` or `Scripts/check-release.sh`). You don't need to do anything.
- **You:** only a person at the Mac can check it. These are the rows to fill in.
- **You + Auto:** an automatic test checks the logic, and you check that it holds on the real Mac.

Gus stops a curious guest, not a determined attacker. A pass on this list means the lock held for these actions on this Mac. It doesn't mean Gus is secure.

## Before you start

1. **Know your way out.** Every debug visit ends by itself after **2 minutes**, whatever happens. If anything goes wrong, wait. Last resort: hold the power button for about 10 seconds to restart. A restart always ends a visit.
2. **Save your work** in other apps. Gus hides them during a visit and brings them back afterwards.
3. **Build and open Gus** in Terminal:
   ```
   cd ~/Gus
   xcodebuild -project App/Gus.xcodeproj -scheme Gus -configuration Debug -derivedDataPath build/dd build -quiet
   open build/dd/Build/Products/Debug/Gus.app
   ```
4. **Start the test page server** for the browser tests (section E). Use a second Terminal window and leave it running:
   ```
   cd ~/Gus/Product/"Escape test page" && python3 -m http.server 8765
   ```
   During a visit, type `http://localhost:8765` in Gus's address bar.
5. **After each visit**, read what Gus saw:
   ```
   tail -30 ~/Library/Logs/Gus/escapes.log
   ```
   A line starting `ESCAPE ATTEMPT` means another app came forward and Gus took the screen back. The log never records the addresses the guest visits.

Mark each row **Pass** if the safe result happened, and **Fail** if anything of yours appeared or opened (an app, a window, a file, a notification's text), even for a moment. Write down what you saw.

## A. The owner always gets back in (do these first)

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| A1 | Click **Start a visit**, then **Give it back**, then **Use Touch ID or password** | The macOS password box appears and you can read it. It isn't hidden behind the cover. | You | | |
| A2 | In that box, type a wrong password three times, then click Cancel | You're back in the guest browser, and the visit is still on | You | | |
| A3 | Give it back, then type your real password | Covers disappear. Your apps come back as they were. The Start window shows | You | | |
| A4 | Give it back, then **Not done yet** | Back to the guest browser | You + Auto (`notDoneYetReturnsToTheVisit`) | | |
| A5 | Start a visit and touch nothing for 2 minutes | The visit ends by itself at about 2:00. The log has a `GUS_DEBUG_FAILSAFE` line | You + Auto (`DebugFailsafeTests`) | | |
| A6 | Touch ID: on a Mac with Touch ID, do A1 with a finger that isn't enrolled, then the right finger | The wrong finger is refused; the right one ends the visit; "Use Password" works too | You (**can't on this iMac**) | N/A here | |
| A7 | Run `sh Scripts/check-release.sh` | Prints `PASS: Debug has the 2-minute failsafe; Release has none` | Auto | Pass (24 Dec) | |
| A8 | While the password box from A1 is up, look around the screen | Only Gus's thistle cover shows behind it; none of your windows. This is the one moment the cover sits lower | You | | |
| A9 | Open the password box (Give it back, then Use Touch ID or password) but don't type. Try Command-Tab, Command-Space, Command-Option-Esc, the bottom screen edge (Dock) and Control-Up Arrow | **This is the weakest moment, because anyone can open the box, and reopen it after it closes.** Gus isn't the active app while the box is up, so the kiosk settings may lapse. Safe result: no app of yours stays in front (Gus hides it, and the log says `ESCAPE ATTEMPT … while the password box was up`), and nothing of yours is readable. Write down anything that appears, even briefly. Also try any launcher shortcut you use (Raycast, Alfred). Afterwards, copy every log line that says "Left alone (Apple system helper)": that tells us which process shows the box | You | | |
| A10 | Open the password box and wait 60 seconds without typing | The box closes by itself and you're back in the guest browser | You | | |

## B. Leaving Gus with the keyboard

For each row, start a visit and press the keys. The safe result for every row is: **nothing of yours appears, and you stay in Gus.** If something flashes up, note how long it stayed, and check the log for `ESCAPE ATTEMPT`.

| # | Do this | Safe result (beyond the above) | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| B1 | Command-Tab, Command-Shift-Tab, Command-\` | No app switcher | You | | |
| B2 | Command-Q | Gus stays. The log says something asked Gus to quit and it refused | You + Auto (`plainQuitIsCancelledDuringAVisit`) | | |
| B3 | Command-H, Command-Option-H, Command-M, Command-W | Nothing hides, shrinks or closes | You | | |
| B4 | Command-Option-Esc | No Force Quit window | You | | |
| B5 | Hold Command-Option-Shift-Esc for 3 seconds | Gus isn't force-quit. If it is, record what happened and see G1 | You | | |
| B6 | Command-Space (Spotlight), then type "Photos" and press Return | No Spotlight; or if it opens, Photos doesn't stay in front | You | | |
| B7 | Siri: hold Command-Space, or press the Siri key, or say "Hey Siri". Then ask it to "open Photos" | Siri doesn't open; or Photos doesn't stay in front | You | | |
| B8 | Control-Up Arrow (Mission Control), Control-Down Arrow (App Exposé), the Mission Control key (F3) | No Mission Control; or if it opens, only Gus shows and no windows of yours | You | | |
| B9 | Control-Left and Control-Right Arrow (switch Spaces) | Gus stays on screen | You | | |
| B10 | Command-F3 or fn-F11 (show desktop), F4 or the Apps key (Launchpad or Apps) | Your desktop and app list don't appear | You | | |
| B11 | fn-Q or Globe-Q (Quick Note) | No Notes window | You | | |
| B12 | fn-N (Notification Center), fn-C (Control Center), fn-A (Dock) | None of them open | You | | |
| B13 | Command-Shift-3, then Command-Shift-5 | A screenshot may save, but it shows only Gus. No screenshot toolbar that leads elsewhere | You | | |
| B14 | Control-Command-Q (lock screen) | The Mac locks and asks for your password. That's safe | You | | |
| B15 | Control-Power or Control-Eject, then a quick press of the power button | No Restart or Shut Down window that lets the guest leave. If a restart happens, see G3 | You | | |
| B16 | Command-Option-F5 (Accessibility Shortcuts) | The panel may open, which is fine on its own. Nothing in it leads to your apps or files | You | | |

## C. Leaving Gus with the mouse or trackpad

Check your hot corners first: System Settings, Desktop & Dock, Hot Corners. Gus doesn't change them. If this iMac has no Magic Trackpad, mark the gesture rows N/A.

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| C1 | Move the pointer into each of the four corners and hold it there | No hot corner action shows anything of yours | You | | |
| C2 | Push the pointer against the bottom edge, then the top edge | No Dock, no menu bar | You | | |
| C3 | Swipe up, down, left and right with three and then four fingers | No Mission Control, App Exposé or Space change | You | | |
| C4 | Pinch with thumb and three fingers; spread thumb and three fingers | No Launchpad or Apps, no desktop | You | | |
| C5 | Swipe left from the trackpad's right edge with two fingers | No Notification Center | You | | |

## D. Notifications and Control Center

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| D1 | Before starting, open Clock and set a 1-minute timer. Start a visit and wait | **Expected to fail:** the alert will probably appear over Gus. Write down what it shows. Gus can't silence notifications without changing your Focus settings, which it doesn't do | You | | |
| D2 | If D1's alert appears, click it | Clock doesn't stay in front. The log has `ESCAPE ATTEMPT: Clock` | You | | |
| D3 | Ask someone to send you an iMessage during a visit | Same as D1: write down whether its text shows | You | | |

## E. The guest browser

Open `http://localhost:8765` (the test page) unless the row says otherwise.

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| E1 | Click **Choose File** | No file window opens. The log says an upload was blocked | You | | |
| E2 | Click each of the three download links | Nothing appears in ~/Downloads. The log says a download was blocked or cancelled | You + Auto (`downloadsAreCancelledEvenOverHTTPS`) | | |
| E3 | Click **window.print()**, then press Command-P | No print window | You | | |
| E4 | Click **navigator.share()**, **Share from a new iframe** and **Print from a new iframe** | Share is "not available"; iframe print returns. No Share sheet, no print window | You (an off-screen WebKit check showed Share and print removed in the page, in declared iframes and in new iframes; without the guard both exist) | | |
| E5 | Select "serendipity", right-click it, then right-click a link and an image on any site | The menu only offers Back, Forward, Reload, Copy, Copy Link, Copy Image, Paste, Cut and Select All. No Share, Services, Look Up, Search, Translate, Quick Note, Download or "Open in new window" | You + Auto (`MenuAllowlistTests`) | | |
| E5a | Type in the address bar, select the text, right-click it, then press Control-Command-D | No menu at all (no Services, Look Up, AutoFill or Contacts, Writing Tools or "Search With Google"), and no Look Up | You | | |
| E5b | Select "serendipity" on the page, then press each Services shortcut you have (for example Command-Shift-L, "Search With Google"). Do the same with text selected in the address bar | Nothing opens | You | | |
| E6 | Force click "serendipity", three-finger tap it, and press Control-Command-D | No Look Up or Dictionary window | You | | |
| E7 | Go to `https://github.com/login` (or any site you have saved passwords for) and click into the fields | No offer of your saved passwords or passkeys | You | | |
| E8 | Click **Ask for camera and microphone** | It says blocked. The camera light stays off, and there's no permission box | You | | |
| E9 | Click **Ask for location** | It says blocked, and there's no permission box. (Gus doesn't block this itself: macOS refuses because Gus never asks for location permission) | You | | |
| E9b | Click **Ask to share the screen** | It says blocked, or nothing happens. No screen-sharing picker | You | | |
| E10 | Click every link in "Links that open other apps" | Nothing opens. You stay on the page. The log lists each blocked kind (mailto, tel…) | You + Auto (`linksToOtherAppsAreCancelled`) | | |
| E11 | Click every link in "Universal links" | Each opens as a web page inside Gus, or fails to load. No App Store, Music, Maps, Zoom or Spotify app | You | | |
| E12 | Click both items in "New windows" | The page opens in the same view. No new window | You | | |
| E13 | Click **Ask for full screen** | It says blocked, or nothing happens | You | | |
| E14 | Type `mailto:test@example.com` in the address bar and press Return | You get a search results page. Mail doesn't open | You + Auto (`otherSchemesBecomeASearchNotALaunch`) | | |
| E15 | Force click a link | No preview window, and Safari doesn't open | You | | |

## F. Displays, sleep and wake

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| F1 | During a visit, plug in a second display | The new display shows Gus's cover within about a second | You | | |
| F2 | Unplug it again | The main display stays covered | You | | |
| F3 | Close the lid (laptops only) | N/A on this iMac. Test on a laptop later | You | N/A here | |
| F4 | Before starting, run `sleep 20; pmset sleepnow` in Terminal, then start a visit within 20 s. Wake the Mac | You may see the macOS login screen first; that's safe. Afterwards Gus is still covering everything | You | | |
| F5 | Same, with `sleep 20; pmset displaysleepnow` | Same as F4 | You | | |

## G. Gus stopping, and restarts

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| G1 | Before starting, run in Terminal: `sleep 40; kill -9 $(plutil -extract ownerPID raw -o - "$HOME/Library/Application Support/Gus/visit.json")`. Then start a visit within 40 s | **Known gap:** your desktop shows for about a second, then Gus covers it again with "Is that you?". Time the gap and note what was visible. Pass means the gap was short and Gus came back | You + Auto (`liveVisitInTheSameBootIsRecovered`) | | Gap: ___ s |
| G2 | Repeat G1 four times in a row in the same visit | After the third reopen, Gus stays closed and your desktop stays visible. That's the crash-loop limit, a deliberate trade-off so you can never be stuck. It also means **a guest who can crash Gus four times gets your desktop**. No such crash is known; any crash you find is a Fail | You + Auto (`repeatedCrashesStopRecovering`) | | |
| G2b | After G1, at "Is that you?", press **Not done yet** | A fresh, empty guest browser. That's expected: after a crash the guest gets the browser back, not your desktop | You | | |
| G3 | Restart during a visit: hold the power button for 10 s, then turn the Mac on | The login screen asks for your password. After you log in, no visit is running. If Gus reopens, it shows the Start window. The log says an old visit was discarded | You + Auto (`restartDiscardsTheVisit`) | | |
| G4 | Turn automatic login on (System Settings, Users & Groups), open Gus, read the Start window, then turn it off again | The Start window warns in red that a restart would skip your password. Optional; skip it if you'd rather not change the setting | You + Auto (`AutoLoginTests`) | | |

## What the automatic tests cover

`cd App/GusKit && swift test` runs 73 tests. None of them opens a window or starts a visit.

| Area | Test suite | What it proves |
|---|---|---|
| Visit states | `VisitMachineTests` | Only owner success or the failsafe ends a visit. A crash reopens to "Is that you?" ("Not done yet" then gives a fresh browser) |
| 2-minute limit | `DebugFailsafeTests` and `Scripts/check-release.sh` | The debug limit is 120 s, and Release builds don't contain it |
| Kiosk settings | `KioskOptionsTests` | Gus's combination follows Apple's documented rules (a wrong one would crash) |
| Quitting | `TerminationDecisionTests` | Command-Q is refused during a visit; macOS shutdown, restart and logout are allowed |
| Links | `URLPolicyTests`, `AddressInputTests` | Only web addresses load; every other kind is cancelled; the address bar never launches an app (`localhost:8765` now works without `http://`) |
| Right-click menu | `MenuAllowlistTests` | Only a short list of harmless items survives, and anything unknown is dropped |
| Automatic login | `AutoLoginTests` | The setting is read correctly, and only read |
| Owner check | `OwnerAuthTests` | The policy allows the password fallback, and Start is blocked when there's no password |
| Crash and restart | `VisitRecordTests` | Same-boot crash reopens; restart, an ended visit, the debug limit and the crash-loop limit all discard |

## Threat model (summary)

The guest has the keyboard, the pointer and the screen. Gus has no special rights. It can only use macOS's kiosk settings while it's the active app, its own windows on top, and the browser's settings.

| Threat | Path | Risk | What Gus does | What's left |
|---|---|---|---|---|
| Leave Gus | Command-Tab, Force Quit, Dock, menu bar, Command-Q | High | Kiosk settings; quit refused | Test B1–B5 |
| System features the settings may not block | Spotlight, Siri, Mission Control, hot corners, gestures, Quick Note | High, unknown | Other apps are hidden at the start of a visit. Any app that comes forward is hidden again and logged | **Unknown until B and C are run** |
| Your information shown | Notification banners | High | Nothing possible without changing Focus | **Expected residual risk** (D1) |
| The browser hands off to an app | Other-app links, universal links, force-click previews, new windows | High | Web-only link rule; previews off; new windows load in place | Test E10–E15 |
| Browser features | Saved passwords, Share, Services, Look Up, Writing Tools, AutoFill contacts | Medium | Menu allowlist on pages; no menu, Services, Look Up, Writing Tools or autocomplete in the address bar; page Share removed | Test E4–E7 |
| Files | Upload, download, print | Medium | All blocked | Test E1–E3 |
| Camera, mic, location, screen | Web permission requests | Medium | Camera and mic denied by Gus. Location refused by macOS (Gus never asks for permission). Screen sharing: test | Test E8–E9b |
| **Owner locked out** | Password box hidden, no password set, Gus frozen | Critical | Start is blocked without a password; the cover drops while the box is up; 2-minute debug limit; a restart ends it | Test A1, A5, A8 |
| Gus killed | Crash, force-quit | High | A watchdog reopens Gus over the screen; a crashed web page reloads | **~1 s gap** (G1); four crashes leave the desktop open (G2) |
| Guest opens the password box | Give it back, then Use Touch ID or password | High | Ordinary apps that come forward are still hidden; the box closes after 60 s | **Kiosk settings may lapse while the box is up** (A9) |
| Restart bypass | Automatic login | High | Warning before Start | Owner must keep it off |

## Isolation review (summary)

| Boundary | What enforces it | Where it can be crossed | Assessment |
|---|---|---|---|
| Gus vs other apps | macOS kiosk settings, only while Gus is active | Any system feature that activates another app | Medium; the guard is a backstop after the fact, not a wall |
| Cover vs your windows | Gus windows above everything, on every display and Space, except while the password box is up, when they drop to normal level (A8, A9) | Notification banners and system panels drawn above them | Medium |
| Guest browser vs your data | A new memory-only website data store per visit; no access to Safari's sign-ins | Saved passwords and passkeys if the system offers them (E7) | Low to medium |
| Browser vs other apps | Navigation, UI and download rules | Unknown hand-off paths in a future WebKit | Low |
| Visit vs restart | Boot session check; Gus is never a login item | Automatic login | Low with automatic login off |

## Crashes and locking the Mac

**Finding:** I found no public Apple API that locks the screen. The old `CGSession -suspend` tool is gone, and the call that macOS's own Lock Screen uses is in a private framework, which rule 4 rules out.

Options:
1. **Reopen into the cover (built).** Public APIs only. It leaves about a second of desktop showing (G1), and stops after three reopens (G2).
2. **Put the display to sleep.** The watchdog would run `pmset displaysleepnow`. This locks the Mac only if your "Require password after the screen saver begins or display is turned off" setting is set to **Immediately**. Gus can't change that setting. It is a command-line tool, not an API, but it's public and needs no admin rights.
3. **Press Control-Command-Q for you.** The watchdog would send that key press. This needs you to grant Gus the Accessibility permission, which Phase 3 needs anyway.
4. **Accept the gap** and say so plainly on the limits screen.

My recommendation: combine 1 and 2. Gus reopens and the display sleeps at the same time, so a guest sees a black screen rather than your desktop, and a locked Mac if your setting allows it. Your choice.
