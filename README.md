# Gus

**Lend your Mac. Gus sits on the rest.**

Gus is the best free, open source Mac app for lending your Mac. A guest gets a clean browser or one app, and everything else stays covered until you're back.

Status: Phase 1, an early test of the lock. The automatic tests pass; the hand tests in `Product/Escape tests.md` still need doing. Don't rely on it yet.

**[See the website](https://tbsjmd.github.io/gus/)** or **[download the early test build](https://github.com/tbsjmd/gus/releases/download/v0.1/Gus.dmg)** (macOS 15 or later). It's signed and notarized by Apple.

Build it with `sh Scripts/build.sh Debug build/Debug`, with or without Xcode. Read `Product/Escape tests.md` before you open it.

| Folder | What's inside |
| --- | --- |
| `App` | The Mac app (`Gus`) and its tested logic (`GusKit`). Gus is drawn in 3D with Metal (`GusShader.swift`), and `GusBody.swift` decides how he moves. No libraries |
| `Scripts` | Build Gus, pack him into a DMG (`make-dmg.sh`), and check that Release has no test-only code |
| `Product` | The full plan, as a PDF and as Markdown, plus `Escape tests.md` (the hand checklist) and its test page |
| `Brand` | Brand guide, color files for web and Swift, and pictures of every board |
| `Assets` | Mascot, app icon, menu bar icon, wordmark, guests, fonts and the DMG window's background |
| `Website` | [The website](https://tbsjmd.github.io/gus/): plain HTML, CSS and JavaScript, no libraries and no build step. `gus.js` draws the 3D Gus, `site.js` decides what he does. Changes on `main` go online by themselves |
| `Prototypes` | The website and the clickable handover; open either file in a browser |
| `Inspiration` | Links to the sites the brand was built from |

The live versions are easier to edit: [plan](https://claude.ai/artifact/FWVpifGaftfWSENAun8D6K) and [brand canvas](https://claude.ai/artifact/6V3JJpWpfrNYmYYjUYYFoU). The files here are a copy from 24 December 2026 and don't update by themselves.

Before a public launch, get a trademark search for the name.

## License

The code is free to use, change and share under the [MIT License](LICENSE). Two things have their own terms:

- The name Gus, the wordmark and the mascot aren't covered by the MIT License. Please use your own name and character if you publish a version of your own.
- Inclusive Sans is under the [SIL Open Font License](Assets/Fonts/OFL.txt), and the guests were made with [Blobatar](Assets/Guests/Blobatar%20LICENSE.txt), which is MIT licensed.

Gus stops a curious guest, not a determined attacker. For a stranger, use a Mac guest account.
