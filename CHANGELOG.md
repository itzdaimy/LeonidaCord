# Changelog

## v1.1.1 (2026-12-28)

- Added support for Tequila v0.8.1, in both Classic and Native. Select it in Setup, then play as usual. It can be installed alongside the other launchers.
- LeonidaCord shows up in Tequila's **Mods** page, and Setup and Doctor keep it disabled if you turn it off there.
- Added LeonidaCord Doctor beside `tequila.exe`. It warns when all mods are off or when Tequila's own Discord Rich Presence is on.
- The card now returns after the game restarts itself, such as from Tequila's F1 menu.

## v1.1.0 (2026-12-28)

- Replaced the five rough regions with the game's own map areas. The card can show neighborhoods, cities and towns, counties, and named water, such as **Cruising at 80 km/h in Little Cuba, Vice City**.
- Added `location_detail` to choose how precise the location is and `place_` settings to rename or hide a place. The older `location_` wording settings only apply to add-ons from earlier versions.
- Added an SDK for other mods. Luau scripts and C++ plugins can set text, add places, and read the current location. Turn it off with `show_mods = off`.
- Added **In combat**, **On the phone**, and **Inside a building**.
- Added a small badge on the artwork for the wanted level or the protagonist. Choose it with `small_icon`.
- Changes to `leonidacord.ini` now apply while you play.
- The gameplay add-on is built with VISE v1.1.0 and needs VISE v0.9.0 or newer. Update VISE if gameplay text disappears after updating LeonidaCord.

## v1.0.8 (2026-12-23)

- Added support for LarpMoreBetter v0.8.1. Select it in Setup, then press **Play** as usual. It can be installed alongside Larp and Vodka.
- LeonidaCord shows up in LarpMoreBetter's **Mods** tab, and Setup and Doctor keep it disabled if you turn it off there.
- Added LeonidaCord Doctor beside `larp-launcher.exe`, including checks for Clean Session, paused VISE, and a disabled gameplay add-on.

## v1.0.7 (2026-12-17)

- Enabled Discord's GTA VI Game Profile by default. Click the game title in Discord to open it.
- Added `console = xbox` and `console = ps5` at the top of `leonidacord.ini` to choose artwork. Xbox is the default.
- Updated LeonidaCord Doctor to test the selected Game Profile and artwork. Existing `game_profile = off` choices still use the standard LeonidaCord card.
- Added LeonidaCord Doctor to Vodka and a **Restore default settings** option for both launchers. Doctor backs up the current `leonidacord.ini` before resetting it.

## v1.0.6 (2026-12-14)

- Expanded optional VISE presence on LarpCity and Vodka with wanted levels up to six stars, Jason and Lucia, and vehicle speed in mph or km/h.
- Added skydiving, underwater diving, climbing, sprinting, and incapacitation labels.
- Added a fully commented INI for controlling which gameplay details are shared, the wording and layout of both Discord fields, speed units and rounding, artwork, and elapsed time. Reinstalling appends missing options and explanations to the existing INI while keeping your choices.
- Added an experimental `game_profile` option that tries Discord's GTA VI catalog ID and falls back to the LeonidaCord application if Discord rejects it.
- Moved Larp launcher process checks and Doctor's INI validation into C++.
- Kept compatibility with older Larp startup hooks and VISE add-ons that publish movement and region only.

## v1.0.5 (2026-12-13)

- Added optional VISE gameplay text for Vodka, including movement, approximate regions, loading, and cutscenes.
- Bundled setup installs the gameplay add-on in Vodka's `plugins` folder and adds the opt-in setting to `leonidacord.ini`.

## v1.0.4 (2026-12-13)

- Added basic Discord Rich Presence for Vodka through its native mod loader. The card shows the game title, artwork, and elapsed time without VISE. Optional text such as "walking in X" is planned.
- Both installers now offer Larp, Vodka, or both. Setup installs the Vodka mod automatically and preserves your artwork setting and mod toggle when you rerun it.
- Added `leonidacord-doctor.exe` to the Larp installation for setup checks, repair, a short Discord test, and a local ZIP report for GitHub issues.
- Each tagged GitHub release now shows the notes for its version from this changelog.

## v1.0.3 (2026-12-12)

- Added **Riding a motorcycle**, **Cycling**, and **Boating** to the optional VISE activity text.
- Added **Flying** for aircraft in the air and **In an aircraft** while on the ground.
- Added **Loading** and **In a cutscene**. These generic labels take precedence over movement and omit the region.
- Updated the gameplay and configuration guides to explain the new labels and what Discord receives.
- Added the LeonidaCord logo and Discord previews for both covers and gameplay text to the README.

## v1.0.2 (2026-12-11)

First tagged release.

- Included the Windows x64 companion with automatic presence for the stock LarpCity Series X and Series S launchers. The card shows the game title, artwork, and elapsed time, keeps the original timer after a Discord restart, and clears when the runner exits.
- Switched the companion and standalone test tool to Discord's local IPC. Upgrades remove the old Discord Social SDK DLL.
- Split the Basic and VISE-bundled builds into separate output directories and installer filenames. A Basic build now leaves an existing bundled installer intact.
- Added `build.bat` support for the local VISE SDK and pinned GitHub builds to the VISE 0.4.0 SDK headers. Basic setup builds without the VISE SDK.
- Added GitHub Actions to build both installers and publish them from matching version tags. The build reuses an installed Inno Setup 6 compiler when available.
- Added the MIT license, third-party notices, public setup and troubleshooting guides, and contribution and security documentation.

## v1.0.1 (2026-12-11, private build)

- Added optional VISE activity text for standing, walking, running, driving, riding as a passenger, and swimming, with an approximate region when available.
- Bundled `LeonidaCordVise.asi` and installed it automatically into `bin/plugins`, including on stock LarpCity installs where VISE can be added later.
- Added `text = off` to new or existing `leonidacord.ini` files that lack the setting. Upgrades preserve existing artwork and text settings.
- Made setup track its own plugin file for repair, folder moves, and uninstall while preserving other plugins.

## v1.0.0 (2026-12-11, private build)

- Added the background Discord Rich Presence companion for GTA VI through LarpCity. It starts with the normal launcher, shows artwork and an elapsed timer, and tracks the runner until exit.
- Added a per-user Windows installer with a LarpCity folder picker and an Installed Apps uninstall entry. Setup manages the LeonidaCord block in `user.ps1` and preserves user settings during repair and uninstall.
- Added artwork selection through `image = cover` or `image = cover2` in `leonidacord.ini` beside LarpCity's `options.ini`.
