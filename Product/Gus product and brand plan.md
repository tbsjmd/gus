# Gus product and brand plan

Dec 24, 2026 · @Ben Friedman

Gus is a free, open source Mac app for lending your Mac without lending your life. A guest gets a clean browser or a single app, and Gus sits on everything else until you’re back.

## The product

Gus answers one question: “Can I borrow your Mac for a second?” You say yes, choose what the guest may use, and hand it over.

- **For:** people whose Mac holds their messages, photos and work, and who sometimes pass it to a friend, child, client or colleague.
- **Promise:** the guest sees one browser or one app. Leaving it takes your fingerprint or password.
- **Feeling:** warm and a little funny. The guest is welcomed, never treated as a suspect.
- **Not a goal:** parental controls, exam proctoring, employee monitoring or protection from a thief.
- **It fails if:** the owner is ever locked out, or the app claims more safety than it gives.

## Experience

Handing over should take two clicks, and taking back should take one touch.

1. **Wake Gus.** Click him in the menu bar, or press a shortcut.
2. **Choose what they can use.** Pick a clean browser or one of your apps. Your last choice is already selected.
3. **Set the time.** Choose 15 minutes, 30 minutes or until you’re back.
4. **Hand it over.** Everything else goes under Gus, behind a full-screen cover. The guest sees a friendly hello.
5. **Come back.** The guest or you press Give it back. Touch ID or your Mac password moves Gus.
6. **Tidy up.** The clean browser’s history, cookies and sign-ins are erased. Your windows come back as you left them.

When time runs out, Gus covers the screen and waits for you. The guest never lands on your desktop.

## Approaches

Build the clean browser first, because it is the only mode where Gus can use Apple’s own kiosk controls. Those controls apply only [while the app that sets them is active](https://developer.apple.com/tutorials/data/documentation/appkit/nsapplication/presentationoptions-swift.property.md). A browser inside Gus keeps Gus active; Safari or Photos would not.

| Approach | Strength | Cost | Decision |
| --- | --- | --- | --- |
| Browser built into Gus | Apple’s kiosk controls, and no access to your own sign-ins | Covers web tasks only | Version one |
| Wall around one of your apps | Works with apps you already own | Needs Accessibility permission; weaker, because your data in that app stays visible | Version one, labelled as lighter protection |
| Apple’s assessment mode | Strongest; macOS blocks other apps itself | Needs an [entitlement Apple grants for assessment apps](https://developer.apple.com/documentation/automaticassessmentconfiguration/preparing-an-educational-assessment-app-for-distribution.md) | Rejected |
| A separate macOS guest account | Real separation of files | Slow to switch, and outside the app’s control | Recommend it for strangers |

### How it is made

- Native Swift: SwiftUI for screens, AppKit for windows and kiosk controls.
- WebKit with a temporary data store for the clean browser.
- LocalAuthentication for Touch ID, with the Mac password as the fallback.
- A small watchdog that locks the Mac if Gus crashes during a visit. The locking method needs a test, because I know of no public Apple call for it.
- No accounts, analytics or server.

## Version one

Version one does the handover perfectly and leaves everything else out.

| Area | In version one | Later |
| --- | --- | --- |
| What they can use | Clean browser, one app | Several apps, saved setups |
| Time | 15 minutes, 30 minutes, until return | Custom lengths |
| Return | Touch ID, Mac password | Apple Watch |
| Browser | Tabs, back, reload, zoom | Allowed-site lists for children |
| Files | Uploads and downloads off | A visit folder the host reviews |
| Displays | Every display covered | Per-display choices |
| Access | VoiceOver, keyboard use, larger text | More languages |

The target is macOS 15 and later on Apple silicon and Intel.

## Security

Gus stops a curious guest, not a determined attacker. The app and website must both say so.

| Situation | What the guest gets |
| --- | --- |
| Curious friend, clean browser | One temporary browser |
| Curious friend, one app | That app and everything already inside it |
| Guest restarts the Mac | The normal login screen, if automatic login is off |
| Skilled attacker with time | Not covered; use a guest account or do not lend |

Gus checks for automatic login before the first visit and explains the risk if it is on.

### Escape tests

Every release must pass this list on each supported macOS version, for both modes.

- [ ] Command-Tab, Spotlight, Siri and the Force Quit window
- [ ] Mission Control, hot corners and trackpad gestures
- [ ] Notifications, Control Center and the menu bar
- [ ] Open, save, print and share windows
- [ ] Links that try to open another app
- [ ] Plugging in a display, closing the lid and waking from sleep
- [ ] Force-quitting Gus during a visit
- [ ] Failed Touch ID, then password, always lets the owner back in

## Brand

Gus is a pebble who sits on your stuff until you’re back. That one joke carries the whole brand. The visual work is on the [Gus brand canvas](https://claude.ai/artifact/6V3JJpWpfrNYmYYjUYYFoU).

- **Name:** Gus is “guests” cut short, and an easy name to say.
- **Line:** Lend your Mac. Gus sits on the rest.
- **Mascot:** an original paprika pebble with two capsule eyes, in the style of [Blobatar](https://blobatar.dev/). Guests can be drawn with Blobatar itself, which is MIT licensed.
- **Manners:** Gus watches the owner’s files, never the guest.
- **Type:** [Inclusive Sans](https://uncut.wtf/sans-serif/inclusive-sans/) by Olivia King, found on Uncut and free under the SIL Open Font License. The wordmark is drawn by hand.
- **Paid alternative:** [Ohno Softie](https://ohnotype.co/fonts/softie) ($99) suits Gus well. Check its licence before putting it in a public repository.

The colours started as [Khroma](https://www.khroma.co/generator) pairs and were combined in [Coolors](https://coolors.co/dbd0ee-dc5126-47312b-f3f4be-eda4b5), which supplied the names.

| Colour | Hex | Use |
| --- | --- | --- |
| Thistle | #DBD0EE | The main ground |
| Spicy paprika | #DC5126 | Gus, and only Gus |
| Deep mocha | #47312B | Text and buttons |
| Cream | #F3F4BE | Light ground, and text on mocha |
| Pink mist | #EDA4B5 | Guests and accents |

### Voice

Plain, warm and a little funny. Never funny about security limits.

| Moment | Say | Avoid |
| --- | --- | --- |
| Start | Hand it over | Enable lockdown |
| Welcome | Hi! Make yourself at home. | Restricted access |
| Time is up | Time’s up. Please pass the Mac back. | Session expired |
| Unlock | Is that you? | Authentication required |
| Finished | All yours again. | Data wiped successfully |

Premium comes from restraint: five colours, one typeface, one character, and no badges, upsells or pop-ups.

## Roadmap

Each phase starts only when the gate before it is met. If the lock test fails for the one-app mode, version one ships with the clean browser alone.

*Diagram: The lock must hold before anything else is built (build order, four phases and three gates)*

1\. Lock test · Throwaway build with a wall and a door\
2\. Clean browser mode · The full handover, branded and accessible\
3\. One-app mode · Accessibility permission and plain limits\
4\. Public release · Signed download, source code and website\
Every escape test passes in the test build · Five hosts hand over without help · Outside review finds no easy way out

## Launch and risks

The idea is not unclaimed. Gus’s opening is the handover itself: a temporary browser, everything else covered, and a character people remember.

| Alternative | What it does | Where Gus differs |
| --- | --- | --- |
| [FaceGate](https://digitaltrends.com/computing/this-free-mac-app-lets-you-lock-individual-apps-with-face-unlock-and-touch-id) | Free and open source; locks the apps you choose | Covers everything except one browser or app |
| [Cisdem AppCrypt](https://www.cisdem.com/resource/guided-access-mac.html) | Can block all apps except those on a list | Adds a clean browser and a handover ritual; open source |
| macOS guest account | Separate account with separate files | Starts in place, with no account to switch |

### Launch

- Publish the code on GitHub under the MIT licence, and keep the name and mark reserved.
- Offer a signed and notarized download, then Homebrew. The one-app mode is unlikely to fit the Mac App Store’s sandbox.
- Launch with a short film of one handover, the escape test results and a plain page on limits.
- Judge success by hosts who use it a second time, reported by interview, since the app collects nothing.

### Risks

| Risk | Response |
| --- | --- |
| A macOS update opens an escape | Run the escape tests on every beta; warn users inside the app |
| The owner is locked out | Password fallback always works; restarting always ends a visit |
| People expect vault-grade security | State the limits before the first visit |
| The name conflicts with another mark | Get a trademark search before public release |

## Decisions needed

- [ ] Clear the name Gus, approved on 24 December 2026, for public use. A quick search found an older Mac app, Gus for Google Calendar, and a food tracker, Gus GLP-1. Domains are unchecked, and it needs a trademark search.
- [ ] Approve the clean browser as the first mode.
- [ ] Choose who holds the Apple Developer membership needed to sign the download.
- [ ] Approve the lock test as the first thing built.

## Sources

- [Apple: presentationOptions](https://developer.apple.com/tutorials/data/documentation/appkit/nsapplication/presentationoptions-swift.property.md)
- [Apple: preparing an assessment app](https://developer.apple.com/documentation/automaticassessmentconfiguration/preparing-an-educational-assessment-app-for-distribution.md)
- [Digital Trends on FaceGate](https://digitaltrends.com/computing/this-free-mac-app-lets-you-lock-individual-apps-with-face-unlock-and-touch-id)
- [Cisdem on guided access for Mac](https://www.cisdem.com/resource/guided-access-mac.html)
