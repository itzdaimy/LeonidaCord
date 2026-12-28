# Configuration

Edit `leonidacord.ini` beside LarpCity's `options.ini`, `vodka.exe`, LarpMoreBetter's `larp-launcher.exe`, or `tequila.exe`. Save as UTF-8. LeonidaCord applies changes within a few seconds, also while you play. When you reinstall, Setup preserves the existing file and appends missing options with explanations under `LeonidaCord settings added by Setup`. Most added options are commented out so you can enable individual overrides. The full example is also in the LeonidaCord install folder as `leonidacord.example.ini`. [Full INI example](../installer/leonidacord.example.ini)

## Common options

| Setting | Values and defaults |
| --- | --- |
| `game_profile` | `on` by default. Click the GTA VI title to open Discord's Game Profile. Set to `off` for the standard LeonidaCord card. |
| `console` | `xbox` by default. Use `ps5` or `ps` for PlayStation artwork with the Game Profile. |
| `timer` | `on` by default. Set to `off` to hide elapsed time. |
| `text` | `off` by default. Set to `on` to share gameplay with the optional [VISE add-on](VISE.md). |
| `show_location`, `show_wanted`, `show_character`, `show_speed` | Each defaults to `on` when gameplay text is enabled. Set any to `off` to hide that information. |
| `location_detail` | `area` by default, for places such as **Little Cuba, Vice City**. Use `city` for the city or town only, or `county` for the county only. |
| `small_icon` | `auto` by default. Shows a badge on the artwork for the wanted level, or the protagonist when you are not wanted. Use `character`, `wanted`, or `off`. It needs `text = on`. |
| `show_mods` | `on` by default. Set to `off` to ignore text and places from other mods. [SDK](SDK.md) |
| `speed_unit` | `mph` by default. Use `kmh` for km/h. |
| `speed_min` | Minimum speed to display, in the chosen unit, before rounding. Whole numbers from 0 to 100. Defaults to 5. |
| `speed_step` | Round to the nearest multiple in the chosen unit. Whole numbers from 1 to 25. Defaults to 5. |

Keys and values are case-sensitive. `;` and `#` start comments, including after a value. The last active entry for a key wins. Omitted settings and invalid numbers or switches use their defaults.

## Customize the text

By default, the two Discord fields can show **Cruising at 45 mph in Little Cuba, Vice City** and **Wanted 3 stars | Playing as Lucia**. Change `details_format` and `state_format` to put fragments on either field. An empty field value hides that field.

| Token | What it inserts |
| --- | --- |
| `{activity}` | Movement or transition label, including vehicle speed when available. |
| `{location}` | A location phrase with a leading space. Use `{activity}{location}` to join them. |
| `{area}`, `{city}`, `{county}` | Place names on their own, without a preposition. |
| `{wanted}` | A wanted label when the player has one to six stars. |
| `{character}` | A label for Jason or Lucia when the game identifies them. |
| `{context}` | Wanted and protagonist labels, joined by `context_separator` when both are available. |
| `{speed}`, `{unit}` | The rounded vehicle speed number and `mph` or `km/h`. |

Unavailable tokens expand to empty text. The supplied layout avoids leftover separators by putting the conditional join inside `{context}`. Use the example's `label_*` and `speed_format` options to change the wording. To rename a place, use `place_` followed by its name in lowercase with underscores, such as `place_vcia = Vice City Airport`. An empty value hides that place and shows the city or county instead. A line needs at least two characters and is shortened if it exceeds 128 UTF-8 bytes.

For example, to show speed in km/h, keep the location and wanted level, and hide character identity:

```ini
text = on
speed_unit = kmh
show_character = off
details_format = {activity}{location}
state_format = {wanted}
```

## What Discord receives

Discord receives the game title and any enabled artwork, timer, and formatted gameplay fields. Loading, cutscenes, and incapacitation use generic labels. The VISE add-on looks up your coordinates within the runner. Discord receives only the place names you enable, and the badge is an image from the LeonidaCord repository. Discord's activity sharing settings control who can see your activity. [Gameplay text](VISE.md) · [Discord IPC](how-it-works.md#discord-ipc)

## Discord Game Profile

The Xbox setting uses Discord's default GTA VI catalog icon. With a small icon enabled, LeonidaCord sends the same icon as an image so the badge has artwork to sit on. The PS5 setting uses the PlayStation artwork from native console activity. Both use the same GTA VI catalog application ID so the game title can open the Game Profile.

If Discord rejects the catalog activity, LeonidaCord uses its standard card for the rest of the session. Existing active settings keep their values on reinstall. An INI without an active `game_profile` setting uses the new default.

## Where the artwork comes from

The standard LeonidaCord card uses the `cover` asset on the LeonidaCord application (`1580938487501168728`). An existing `image = cover2` or `image = off` entry still applies to this card. `image = off` omits custom artwork.

A fork with its own artwork can register its own Discord application, upload the assets there, and update the application ID in [`src/presence_settings.h`](../src/presence_settings.h), Doctor's fallback in [`scripts/leonidacord-doctor.ps1`](../scripts/leonidacord-doctor.ps1), and the companion mutex in [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss). Use an independent installer AppId and install directory if the fork needs to install alongside LeonidaCord. [Testing a custom asset key](building-and-testing.md#test-discord-without-the-game)
