# Changelog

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
