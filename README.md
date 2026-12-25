# Gus

**Lend your Mac. Gus sits on the rest.**

Gus is a free, open source Mac app for lending your Mac. A guest gets a clean browser or one app, and everything else stays covered until you're back.

Status: Phase 1, a throwaway test of the lock. The automatic tests pass; the hand tests in `Product/Escape tests.md` still need doing. Don't rely on it yet.

Build it with `sh Scripts/build.sh Debug build/Debug`, with or without Xcode. Read `Product/Escape tests.md` before you open it.

| Folder | What's inside |
| --- | --- |
| `App` | The Mac app (`Gus`) and its tested logic (`GusKit`) |
| `Scripts` | Build Gus, and check that Release has no test-only code |
| `Product` | The full plan, as a PDF and as Markdown, plus `Escape tests.md` (the hand checklist) and its test page |
| `Brand` | Brand guide, color files for web and Swift, and pictures of every board |
| `Assets` | Mascot, app icon, menu bar icon, wordmark, guests and fonts |
| `Website` | The website: plain HTML and CSS, no build step. Open `index.html` in a browser |
| `Prototypes` | The website and the clickable handover; open either file in a browser |
| `Inspiration` | Links to the sites the brand was built from |

The live versions are easier to edit: [plan](https://claude.ai/artifact/FWVpifGaftfWSENAun8D6K) and [brand canvas](https://claude.ai/artifact/6V3JJpWpfrNYmYYjUYYFoU). The files here are a copy from 24 December 2026 and don't update by themselves.

Before a public launch:

- Get a trademark search for the name.
- Replace `[GITHUB LINK]` in `Prototypes/website.html`.
