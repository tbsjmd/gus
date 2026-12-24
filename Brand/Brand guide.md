# Gus brand guide

Gus is a pebble who sits on your stuff until you're back. That one joke carries the brand.

- **Name:** Gus, "guests" cut short. Always "he".
- **Line:** Lend your Mac. Gus sits on the rest.
- **Personality:** plain, warm, a little funny. Never funny about security limits.

## Mascot

| File in `Assets/Mascot` | When to use it |
| --- | --- |
| `gus-awake` | The default, and the app icon |
| `gus-asleep` | No guest |
| `gus-on-duty` | A visit is under way |
| `gus-hold-on` | Asking for Touch ID, or something needs a look |
| `gus-welcome-back` | The owner has returned |
| `gus-all-clear` | The visit is tidied away |
| `gus-on-windows` | The main illustration |

- Gus watches the owner's files, never the guest.
- He is always paprika, and nothing else is.
- Change only his eyes. Don't add arms, a mouth or accessories.

## Color

| Name | Hex | Use |
| --- | --- | --- |
| Thistle | #DBD0EE | Main ground |
| Spicy paprika | #DC5126 | Gus, and only Gus |
| Deep mocha | #47312B | Text and buttons |
| Cream | #F3F4BE | Light ground, and text on mocha |
| Pink mist | #EDA4B5 | Guests and accents |

Mocha text is readable on Thistle (8.2:1), Cream (10.6:1) and Pink mist (6.1:1). Don't put small text on Paprika.

Ready to use: `colors.css`, `colors.json` and `GusColors.swift`.

## Type

Inclusive Sans for everything: bold and tight for titles, regular for reading. The fonts and their license are in `Assets/Fonts`. Keep `OFL.txt` with the fonts when you ship them.

The wordmark is drawn, so use the files in `Assets/Wordmark` and don't type it out.

## Icons

- `Assets/App icon/Gus.icns` is the Mac app icon.
- `Assets/Menu bar/gusTemplate` is black on clear. Set it as a template image and macOS colors it for light and dark menu bars.

## Voice

| Moment | Say | Avoid |
| --- | --- | --- |
| Start | Hand it over | Enable lockdown |
| Welcome | Hi! Make yourself at home. | Restricted access |
| Time is up | Time's up. Please pass the Mac back. | Session expired |
| Unlock | Is that you? | Authentication required |
| Finished | All yours again. | Data wiped successfully |

## Credits

- Gus is an original character, drawn in the style of [Blobatar](https://blobatar.dev/).
- The four guests were made with Blobatar, which is MIT licensed. Its license is in `Assets/Guests`.
- Inclusive Sans is by Olivia King, under the SIL Open Font License.
