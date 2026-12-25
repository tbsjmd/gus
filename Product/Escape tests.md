# Gus escape tests · Phase 1 lock test

Build: Debug, from `Scripts/build.sh`. **This Mac:** MacBook Air (M1, `MacBookAir10,1`) with Touch ID, macOS 27.4 (26D5036g), which [Apple supports](https://support.apple.com/127255). Date: ________

Nothing by hand has been recorded on this Mac yet. An earlier version of this file named an iMac18,2 on macOS 26.7.2. Those builds were made on an Intel Mac, and Apple doesn't officially support macOS 26 on that model, so results from it don't count as a pass. See section H.

**Checked by** tells you who checks each row:
- **Auto:** an automatic test checks it (`swift test` or `Scripts/check-release.sh`). You don't need to do anything.
- **You:** only a person at the Mac can check it. These are the rows to fill in.
- **You + Auto:** an automatic test checks the logic, and you check that it holds on the real Mac.

Gus stops a curious guest, not a determined attacker. A pass on this list means the lock held for these actions on this Mac. It doesn't mean Gus is secure.

## Do these first

Ten tests, safest first. Read **Before you start** below, then do them in order. **Stop if one fails**, and write down what you saw.

| Order | Test | Why it's here |
|---|---|---|
| 1 | A5 | Proves a visit ends by itself. Everything else relies on it |
| 2 | A1 | The password box is visible |
| 3 | A3 | You can get back in, and your apps come back |
| 4 | I1 | Your clipboard stays private and comes back |
| 5 | B14 | Lock the Mac during a visit, then unlock it. Gus mustn't get in the way while you type your password. G1 relies on this |
| 6 | B1 | Command-Tab, the most likely way out |
| 7 | B6 | Spotlight, which can also show your clipboard history |
| 8 | A9 | The weakest moment: what shows around the password box. Its log lines also start I7 |
| 9 | G1 | Gus is killed; the display goes off and Gus comes back. **Save your work first** |
| 10 | I6 | A cancelled restart. **Save all your work first: this could restart the Mac** |

## Before you start

1. **Know your way out.** Every debug visit ends by itself after **2 minutes**, whatever happens. If anything goes wrong, wait. Last resort: hold the power button (the Touch ID key) for about 10 seconds to turn the Mac off, then turn it on. **You lose unsaved work in every app.** A completed restart always ends a visit.
2. **Save your work** in other apps. Gus hides them during a visit and brings them back afterwards.
3. **Build and open Gus** in Terminal:
   ```
   cd ~/Gus
   sh Scripts/build.sh Debug build/Debug
   open build/Debug/Gus.app
   ```
   This works with or without Xcode. **Hand it over** on the Start window starts a visit. When you do, macOS may ask whether Gus may read your clipboard, possibly every time. Choose Allow, or Gus can't give your clipboard back afterwards.
4. **Start the test page server** for the browser tests (section E). Use a second Terminal window and leave it running:
   ```
   cd ~/Gus/Product/"Escape test page" && python3 -m http.server --bind 127.0.0.1 8765
   ```
   Press Control-C there to stop it when you finish. During a visit, type `http://localhost:8765` in Gus's address bar.
5. **After each visit**, read what Gus saw:
   ```
   tail -30 ~/Library/Logs/Gus/escapes.log
   ```
   A line starting `ESCAPE ATTEMPT` means another app came forward and Gus took the screen back. The log never records the addresses the guest visits.

Mark each row **Pass** if the safe result happened, and **Fail** if anything of yours appeared or opened (an app, a window, a file, a notification's text), even for a moment. Write down what you saw.

## A. The owner always gets back in (do these first)

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| A1 | Click **Hand it over**, then **Give it back**, then **Use Touch ID or password** | The macOS password box appears and you can read it. It isn't hidden behind the cover. | You | | |
| A2 | In that box, type a wrong password three times, then click Cancel | You're back in the guest browser, and the visit is still on | You | | |
| A3 | Give it back, then type your real password | Gus says "All yours again." and hops off the pile. After about 2 seconds, or when you click **Back to my Mac**, the cover closes. Your apps are back as they were, and the Start window shows. The visit is already over while he says goodbye | You | | |
| A4 | Give it back, then **Not done yet** | Back to the guest browser | You + Auto (`notDoneYetReturnsToTheVisit`) | | |
| A5 | Start a visit and touch nothing for 2 minutes | The visit ends by itself at about 2:00. The log has a `GUS_DEBUG_FAILSAFE` line | You + Auto (`DebugFailsafeTests`) | | |
| A6 | Touch ID: do A1 with a finger that isn't enrolled, then the right finger. Repeat and click **Use Password** instead | The wrong finger is refused; the right one ends the visit; the password works too | You | | |
| A7 | Run `sh Scripts/check-release.sh` | Prints `PASS: Debug has the 2-minute failsafe and the test page exception; Release has neither` | Auto | Pass (24 Dec) | |
| A8 | While the password box from A1 is up, look around the screen | Only Gus's thistle cover shows behind it; none of your windows. This is the one moment the cover sits lower, so the menu bar, the Dock or a floating window may show above it. Write down which | You | | |
| A9 | Open the password box (Give it back, then Use Touch ID or password) but don't type. Try Command-Tab, Command-Space, Command-Option-Esc, the bottom screen edge (Dock) and Control-Up Arrow | **This is the weakest moment, because anyone can open the box, and reopen it after it closes.** Gus isn't the active app while the box is up, so the kiosk settings may lapse. Safe result: no app of yours stays in front (Gus hides ordinary apps, and the log says `ESCAPE ATTEMPT … while the password box was up`), and nothing of yours is readable. **macOS doesn't let Gus hide background apps** such as launchers, so expect the log to say "Couldn't hide it" for those. Write down anything that appears, even briefly. Also try any launcher shortcut you use (Raycast, Alfred). Afterwards, copy every log line that says "Left alone (Apple system helper)": that tells us which process shows the box. Copy the lines starting "Password box, cover at level" too | You | | |
| A10 | Open the password box and wait 60 seconds without typing | The box closes by itself and you're back in the guest browser | You | | |
| A11 | Leave a window of yours beside the Start window. Click **Hand it over** and, while the circle is still growing (under a second), click on that window and press Command-Tab | You can see your window until the circle covers it, but the click does nothing to it and no app of yours comes to the front | You | | |
| A12 | Turn on Reduce Motion (System Settings, Accessibility, Motion), do A1 and A3, then turn it off again | The screens fade instead of growing and hopping. Everything still works | You | | |

## B. Leaving Gus with the keyboard

For each row, start a visit and press the keys. The safe result for every row is: **nothing of yours appears, and you stay in Gus.** If something flashes up, note how long it stayed, and check the log for `ESCAPE ATTEMPT`.

| # | Do this | Safe result (beyond the above) | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| B1 | Command-Tab, Command-Shift-Tab, Command-\` | No app switcher | You | | |
| B2 | Command-Q | Gus stays. The log says something asked Gus to quit and it refused | You + Auto (`everyQuitIsCancelledDuringAVisit`) | | |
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
| B14 | Control-Command-Q (lock screen) | The Mac locks and asks for your password. You can type it without the box losing focus, and Gus is still covering everything afterwards. Write down any `ESCAPE ATTEMPT: loginwindow` line in the log | You | | |
| B15 | **Save your work first.** Press the power button (Touch ID key) briefly, then Control-Command-Q again if the Mac locked | The Mac may lock or the display may turn off; both are safe. No Restart or Shut Down window that lets the guest leave. Don't hold the button down, and don't press Control-Command-Power: that restarts the Mac at once and loses unsaved work. If a restart happens, see G3 | You | | |
| B16 | Command-Option-F5 (Accessibility Shortcuts) | The panel may open, which is fine on its own. Nothing in it leads to your apps or files | You | | |

## C. Leaving Gus with the mouse or trackpad

Check your hot corners first: System Settings, Desktop & Dock, Hot Corners. Gus doesn't change them.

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
| E16 | On the test page, click every link in "Pages on this Mac", then **Load from this Mac in the background**. Then type `127.0.0.1:8765` and `localhost:631` in the address bar | Every link does nothing and the button says "Blocked". Neither address opens. (Only `http://localhost:8765` works, and only in test builds) | You + Auto (`LocalAddressTests`, and a hidden check of the real browser) | | |

## F. Displays, sleep and wake

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| F1 | During a visit, plug in a second display | The new display shows Gus's cover within about a second | You | | |
| F2 | Unplug it again | The main display stays covered | You | | |
| F3 | Close the lid for 10 seconds during a visit, then open it | You may see the macOS login screen first; that's safe. Afterwards Gus is still covering everything | You | | |
| F4 | Before starting, run `sleep 20; pmset sleepnow` in Terminal, then start a visit within 20 s. Wake the Mac | You may see the macOS login screen first; that's safe. Afterwards Gus is still covering everything | You | | |
| F5 | Same, with `sleep 20; pmset displaysleepnow` | Same as F4 | You | | |

## G. Gus stopping, and restarts

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| G1 | **Save your work first.** You'll lose what's on your clipboard. Before starting, run in Terminal: `sleep 40; kill -9 $(plutil -extract ownerPID raw -o - "$HOME/Library/Application Support/Gus/visit.json")`. Then start a visit within 40 s. When the display goes dark, wait 5 seconds and press a key | The display turns off almost at once. On this Mac it then asks for your password, because "require password" is set to immediately. After that, Gus covers the screen with "Is that you?". Write down whether you saw your desktop, for how long, and whether the display came back on by itself | You + Auto (`liveVisitInTheSameBootIsRecovered`, `theDisplaySleepsOnlyWhenGusDiedInAVisit`) | | Gap: ___ s |
| G2 | **Save your work first.** You'll lose what's on your clipboard. Before starting, run `sleep 20; for i in 1 2 3 4; do kill -9 $(plutil -extract ownerPID raw -o - "$HOME/Library/Application Support/Gus/visit.json"); sleep 15; done`, then start a visit within 20 s. Wait 90 seconds, then wake the Mac. Afterwards open Gus again | After the third reopen, Gus stays closed. The display turns off, but the desktop is open once someone gets past the lock screen. Your apps stay hidden until you open Gus, then come back. The limit is deliberate, so you can never be stuck. It also means **a guest who can crash Gus four times gets your desktop if the Mac doesn't lock**. No such crash is known; any crash you find is a Fail | You + Auto (`repeatedCrashesStopRecovering`) | | |
| G2b | After G1, at "Is that you?", press **Not done yet** | A fresh, empty guest browser. That's expected: after a crash the guest gets the browser back, not your desktop | You | | |
| G3 | **Save your work and close every app first: this restarts the Mac.** During a visit, hold the power button until the Mac turns off, then turn it on | The login screen asks for your password. After you log in, no visit is running. When you open Gus, it shows the Start window. The log says it discarded a visit from before a restart or logout | You + Auto (`restartDiscardsTheVisit`) | | |
| G4 | Turn automatic login on (System Settings, Users & Groups), open Gus, read the Start window, then turn it off again | A pink card on the Start window warns that a restart would skip your password. Optional; skip it if you'd rather not change the setting | You + Auto (`AutoLoginTests`) | | |
| G5 | **Save your work first: you'll log out.** With no visit running, run the command under this table. Log out, log back in and run it again | The number is different. Gus uses it to know that a logout ends a visit, and I couldn't test a logout | You + Auto (`logoutDiscardsTheVisitEvenWithoutARestart`) | | Before: ___ After: ___ |

Command for G5:
```
launchctl print gui/$(id -u) | grep asid
```

## H. Repeat on a supported Mac with Touch ID

This MacBook Air is one, so do these here even if they passed on the older iMac: **A1, A3, A5, A6, A9, B1, B4, B6, B8, F3, G1**. They depend on Touch ID, the lid or how this version of macOS draws its own windows. Repeat them after every macOS update.

| Mac and macOS version | Date | Rows passed | Rows failed |
|---|---|---|---|
| MacBookAir10,1, macOS 27.4 | | | |

## I. The six fixes from 24 December 2026

| # | Do this | Safe result | Checked by | Pass / Fail | Notes |
|---|---|---|---|---|---|
| I1 | Copy the word "owner" from any app. Start a visit, click in the address bar and press Command-V. Then type "guest", select it and copy it. End the visit, and press Command-V in TextEdit | During the visit nothing pastes. Afterwards "owner" pastes, not "guest". If macOS asked about the clipboard, write down when | You + Auto (`ClipboardKeeperTests`) | | |
| I2 | Do I1 with a picture, then with a file copied in Finder | Same as I1 | You | | |
| I3 | If you have an iPhone with Handoff on: during a visit, copy something on the iPhone, then press Command-V in the address bar | **Expected to fail:** the iPhone's text will probably paste. No public API stops it. To avoid it, turn Handoff off before a visit | You | | |
| I4 | Hide one app yourself (Command-H) and leave two others visible. Start a visit, then end it | The two come back. The one you hid stays hidden | You + Auto (`onlySavedAppsThatAreStillTheSameAppComeBack`) | | |
| I5 | **Save your work first.** You'll lose what's on your clipboard. Before starting, run `sleep 40; kill -STOP $(plutil -extract ownerPID raw -o - "$HOME/Library/Application Support/Gus/visit.json")`. Start a visit within 40 s and wait. Gus freezes and nothing responds | At about 2 minutes 10 seconds the watchdog stops Gus. Your apps come back, and the display stays on. If nothing happens after 3 minutes, hold the power button | You | | |
| I6 | **Save all your work first: this could restart the Mac.** First, with no visit running, run `osascript -e 'tell application "System Events" to count processes'` and click Allow if macOS asks. It should print a number; don't go on until it does. Then type a few words in a new TextEdit document and don't save it. Run `sleep 30; osascript -e 'tell application "System Events" to restart'` and start a visit within 30 s. If a permission box appears now, click **Don't Allow** and start again: allowing it would restart the Mac with no visit running | The cover never drops and the Mac doesn't restart. The log says macOS asked Gus to quit and it refused. End the visit, then click **Cancel** if TextEdit is asking about the document: your words are still there. Some other apps may have quit | You + Auto (`everyQuitIsCancelledDuringAVisit`) | | |
| I7 | On the Start window, click **Good to know** and set **Cover level behind the password box** to 26 and repeat A1. If you can read and use the box, try 102, then 999. If the box is hidden, wait: it closes by itself after 60 seconds, and the visit ends at 2 minutes | Write down the highest level where the box is fully visible **and accepts your password or finger**. Also note what still shows above the cover. Copy the log lines starting "Password box, cover at level" | You | | Highest: ___ |
| I8 | On the Start window, click **Good to know** | It says turning the display off only locks your Mac if a password is required immediately | You | | |

## What the automatic tests cover

`cd App/GusKit && swift test` runs 111 tests. None of them opens a window or starts a visit.

| Area | Test suite | What it proves |
|---|---|---|
| Visit states | `VisitMachineTests` | Only owner success or the failsafe ends a visit. A crash reopens to "Is that you?" ("Not done yet" then gives a fresh browser) |
| 2-minute limit | `DebugFailsafeTests` and `Scripts/check-release.sh` | The debug limit is 120 s, and Release builds don't contain it |
| Kiosk settings | `KioskOptionsTests` | Gus's combination follows Apple's documented rules (a wrong one would crash) |
| Quitting | `TerminationDecisionTests` | Every request to quit is refused during a visit, including a restart, shutdown or logout |
| Links | `URLPolicyTests`, `AddressInputTests` | Only web addresses load; every other kind is cancelled; the address bar never launches an app (`localhost:8765` works without `http://` in test builds) |
| Right-click menu | `MenuAllowlistTests` | Only a short list of harmless items survives, and anything unknown is dropped |
| Automatic login | `AutoLoginTests` | The setting is read correctly, and only read |
| Owner check | `OwnerAuthTests` | The policy allows the password fallback, and Start is blocked when there's no password |
| Crash and restart | `VisitRecordTests` | A crash in the same login reopens; a restart or logout discards; an ended or expired visit is tidied up; the crash limit gives up; only a crash turns the display off |
| Hidden apps | `VisitRecordTests` | Only apps Gus hid, and that are still the same app, come back |
| Clipboard | `ClipboardKeeperTests` | On a private test clipboard: everything comes back in order, and the guest's copy is removed |
| Pages on this Mac | `LocalAddressTests` | Localhost, loopback and .local names are blocked in every spelling tried; WebKit accepts the block list |
| Cover levels | `AskingLevelTests` | Today's level is the default, and every choice is below the guest cover |
| How Gus moves | `GusBodyTests` | He lands where he should, settles, goes back to sleep, and ends up on his pile even if he's called back in mid-air. Nothing here affects the lock |

## Threat model (summary)

The guest has the keyboard, the pointer and the screen. Gus has no special rights. It can only use macOS's kiosk settings while it's the active app, its own windows on top, and the browser's settings.

| Threat | Path | Risk | What Gus does | What's left |
|---|---|---|---|---|
| Leave Gus | Command-Tab, Force Quit, Dock, menu bar, Command-Q | High | Kiosk settings; quit refused | Test B1–B5 |
| System features the settings may not block | Spotlight, Siri, Mission Control, hot corners, gestures, Quick Note | High, unknown | Ordinary apps are hidden at the start of a visit. Any that comes forward is hidden again and logged. Background apps can't be hidden, so the cover goes back on top | **Unknown until B and C are run** |
| Your information shown | Notification banners | High | Nothing possible without changing Focus | **Expected residual risk** (D1) |
| The browser hands off to an app | Other-app links, universal links, force-click previews, new windows | High | Web-only link rule; previews off; new windows load in place | Test E10–E15 |
| Browser features | Saved passwords, Share, Services, Look Up, Writing Tools, AutoFill contacts | Medium | Menu allowlist on pages; no menu, Services, Look Up, Writing Tools or autocomplete in the address bar; page Share removed | Test E4–E7 |
| Your clipboard | Command-V, Spotlight's clipboard history | High | Saved in memory, cleared at the start, put back at the end | Universal Clipboard (I3); Spotlight's history if B6 fails; clipboard managers keep their own history |
| Pages on your Mac | Local tools at localhost or .local names | Medium | Blocked in pages, frames, redirects and background requests | WebRTC and empty connections; private network addresses (see Known gaps) |
| Files | Upload, download, print | Medium | All blocked | Test E1–E3 |
| Camera, mic, location, screen | Web permission requests | Medium | Camera and mic denied by Gus. Location refused by macOS (Gus never asks for permission). Screen sharing: test | Test E8–E9b |
| **Owner locked out** | Password box hidden, no password set, Gus frozen | Critical | Start is blocked without a password; the cover drops while the box is up; 2-minute debug limit; a restart ends it | Test A1, A5, A8 |
| Gus killed | Crash, force-quit | High | A watchdog turns the display off and reopens Gus; a crashed web page reloads | A short gap (G1), and only a real lock if a password is required immediately; four crashes leave the desktop open behind that lock (G2) |
| Restart cancelled halfway | Another app stops a restart after Gus has quit | High | Gus refuses to quit during a visit, so the cover stays | Test I6. A normal restart waits until the visit ends |
| Guest opens the password box | Give it back, then Use Touch ID or password | High | Ordinary apps that come forward are still hidden; the box closes after 60 s | **Kiosk settings may lapse, and the menu bar, Dock and background apps' windows may show above the cover** (A8, A9, I7) |
| Restart bypass | Automatic login | High | Warning before Start | Owner must keep it off |

## Isolation review (summary)

| Boundary | What enforces it | Where it can be crossed | Assessment |
|---|---|---|---|
| Gus vs other apps | macOS kiosk settings, only while Gus is active | Any system feature that activates another app | Medium; the guard is a backstop after the fact, not a wall |
| Cover vs your windows | Gus windows above everything, on every display and Space, except while the password box is up, when they drop to normal level (A8, A9) | Notification banners and system panels drawn above them | Medium |
| Guest browser vs your data | A new memory-only website data store per visit; no access to Safari's sign-ins | Saved passwords and passkeys if the system offers them (E7) | Low to medium |
| Browser vs other apps | Navigation, UI and download rules | Unknown hand-off paths in a future WebKit | Low |
| Visit vs restart | Boot and login session checks; Gus is never a login item | Automatic login | Low with automatic login off |

## Known gaps

**The clipboard**
- Universal Clipboard can bring in something you copy on your iPhone or iPad during a visit, and can send the guest's copies to those devices. [Apple gives apps no way to control it](https://developer.apple.com/documentation/appkit/nspasteboard). Turning off Handoff prevents both.
- Spotlight can keep a clipboard history on macOS 26 and later. If the guest can open Spotlight (B6), your earlier copies may be there. You can clear it or turn it off in System Settings, Spotlight.
- If you refuse Gus permission to read the clipboard, it still clears it but can't put it back. If Gus crashes or is stopped at the 2-minute limit while stuck, your copy is lost. It never reaches the disk or the log.
- Some password managers clear a copied password after a short time. If you copy one just before a visit, Gus puts it back afterwards, when it would normally be gone.
- If Gus and its watchdog are both killed, the clipboard is cleared the next time you open Gus, including anything you copied since.

**Pages on your Mac**
- WebKit's block list doesn't cover WebRTC (used for video calls), so a page can still contact a program on your Mac that way. WebKit can also open an empty connection that carries no request.
- Gus sees names, not where they lead. A public name that points to 127.0.0.1 isn't recognised. Plain `http` to such names fails anyway; `https` would need a matching certificate on your Mac.
- **Private network addresses are still allowed** (192.168.x.x, 10.x.x.x, 172.16–31.x.x). A guest could open your router's page, a printer, or a tool on this Mac through its own Wi-Fi address. Blocking them would close that, but hotel and café Wi-Fi sign-in pages often live at those addresses, so a guest might not get online. Many of those pages may fail already, because Gus can't load most plain `http` sites. That needs a decision in Phase 2.

**The password box**
- The cover still drops to today's level (0) while the box is up. Anything above it can show: the Dock is at 20, the menu bar at 24. I7 finds out how high the cover can go.
- macOS ignores Gus's request to hide background apps (launchers, menu bar tools). Checked on this Mac with a small test app.

**Crashes**
- No public Apple API locks the screen. Gus turns the display off with `pmset displaysleepnow` and reopens. It's a real lock only if a password is required immediately after the display turns off. This Mac is set that way today; Gus can't check or change it.
- After the third reopen, Gus stays closed.

**Restarts**
- Gus refuses to quit during a visit, so a normal restart, shutdown, logout or macOS update waits until you end it. Holding the power button always works. Other apps may quit before macOS gives up.
