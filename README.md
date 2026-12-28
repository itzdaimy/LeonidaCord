# <img src="documentation/images/Logo.png" alt="" width="48" height="48" align="middle"> LeonidaCord

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

LeonidaCord shows Grand Theft Auto VI on your Discord profile when you play through LarpCity, Vodka, LarpMoreBetter, or Tequila on Windows. Set it up once, then use your usual launcher. Discord shows the game title, artwork, and how long you've been playing.

- Starts in the background and clears its activity when the game closes.
- Restores the same session timer if you restart Discord while playing.
- Shows Discord's GTA VI Game Profile with Xbox or PS5 artwork.
- Can show what you are doing and where, such as **Cruising at 80 km/h in Little Cuba, Vice City**, with the optional VISE add-on.
- Lets other mods add their own text and places through an [SDK](documentation/SDK.md).

## Discord preview

| Driving | Walking |
| --- | --- |
| ![Discord activity showing Driving in Vice City](documentation/images/showcase/driving_vc.png) | ![Discord activity showing Walking in Vice City](documentation/images/showcase/Jason_wanted_walking.png) |

## Requirements

- Windows x64 and the Discord desktop app.
- A working LarpCity, Vodka, LarpMoreBetter, or Tequila installation. LeonidaCord works with **LarpCity v1.3.1** (likely supports newer versions, although untested.) through the stock `series-x.cmd` and `series-s.cmd` launchers and with **Vodka v0.7.7**, **LarpMoreBetter v0.8.1**, and **Tequila v0.8.1** through their native mod loaders. Earlier compatible launcher versions still work. [Vodka releases](https://github.com/skuza-oss/vodka/releases) · [LarpMoreBetter releases](https://github.com/larp-more-better/larp-more-better/releases) · [Tequila releases](https://github.com/recompdev/tequila/releases)
- For optional gameplay text, use the bundled setup with **VISE v1.1.0** and GTA VI **1.0.2.1**. The add-on needs VISE v0.9.0 or newer. [VISE compatibility](documentation/VISE.md#build-and-compatibility)

## Install

1. Get a setup from [Releases](https://github.com/itzdaimy/LeonidaCord/releases) when one is available, or [build it yourself](documentation/building-and-testing.md).
2. Close GTA VI and run setup. Select **Larp**, **Vodka**, **LarpMoreBetter**, **Tequila**, or any combination. For Larp, choose the folder with `series-x.cmd` and `series-s.cmd`. For Vodka, choose the folder with `vodka.exe` and `vodka-launcher.exe`. For LarpMoreBetter, choose the folder with `larp-launcher.exe`. For Tequila, choose the folder with `tequila.exe` and `tequila-launcher.exe`.
3. Open Discord and launch GTA VI as usual. In Vodka, leave native mods enabled and click **Play**. In LarpMoreBetter, leave **Clean Session** off and click **Play**. In Tequila, keep mods turned on in the **Mods** page and play in Classic or Native. Make sure Discord's activity sharing is enabled if you want others to see your card.

| Setup | What it installs |
| --- | --- |
| `LeonidaCord-Setup.exe` | Rich Presence for every supported launcher, with the optional VISE gameplay add-on. |
| `LeonidaCord-Basic-Setup.exe` | Rich Presence with the game title, artwork, and elapsed time. |

## Settings

Edit `leonidacord.ini` in the launcher folder you selected in Setup. Changes apply within a few seconds, also while you play.

```ini
game_profile = on
console = xbox

; Optional gameplay text
text = off
```

Set `console = ps5` for the PlayStation artwork. Click the game title in Discord to open the Game Profile. Set `text = on` to share movement, location, vehicle speed, wanted stars, and the active protagonist when VISE provides gameplay data. [Configuration](documentation/configuration.md) · [Full INI example](installer/leonidacord.example.ini)

## Update or uninstall

Open `bin\leonidacord-doctor.exe` inside your LarpCity folder or `leonidacord-doctor.exe` beside `vodka.exe`, `larp-launcher.exe`, or `tequila.exe`. Doctor can check your setup, test Discord, repair LeonidaCord, restore its default settings, or create a ZIP for a GitHub issue. Close GTA VI before testing Discord or repairing. [Troubleshooting](documentation/troubleshooting.md#leonidacord-doctor)

Run setup again to update LeonidaCord, change launcher selections, or move an integration to a new folder. To remove it, uninstall **LeonidaCord** from Windows **Installed apps**. Setup keeps your `leonidacord.ini` and your own launcher settings. See [Installer and uninstall](documentation/installer.md).

## Build from source

Use Windows x64 with CMake 3.21 or newer and Visual Studio's **Desktop development with C++** workload. Install Inno Setup 6 if you want to produce a setup executable.

```powershell
.\build.bat
```

An SDK-free build produces the companion and a standalone Discord test tool. Pass the VISE SDK folder to build the gameplay add-on and bundled setup. See [Building and testing](documentation/building-and-testing.md) for toolchain details and output paths.

## Documentation

| Page | What it covers |
| --- | --- |
| [How it works](documentation/how-it-works.md) | Launcher startup, session detection, and Discord IPC |
| [Configuration](documentation/configuration.md) | Artwork, gameplay text, and what the activity shares |
| [Installer and uninstall](documentation/installer.md) | File locations, updates, folder moves, and cleanup |
| [Gameplay text with VISE](documentation/VISE.md) | The optional add-on, compatibility, and movement and location detection |
| [SDK](documentation/SDK.md) | Text and places from other mods |
| [Building and testing](documentation/building-and-testing.md) | Build variants, the Discord test tool, and release checks |
| [Troubleshooting](documentation/troubleshooting.md) | Missing presence, artwork, gameplay text, and setup errors |
| [Changelog](CHANGELOG.md) | Changes by version |

See [Contributing](CONTRIBUTING.md) to report bugs or propose changes. Use [Security](SECURITY.md) for private vulnerability reports.

## License

LeonidaCord's original code is available under the [MIT License](LICENSE). See [Third-party notices](THIRD_PARTY_NOTICES.md) for VISE attribution and artwork.

LeonidaCord is an independent project. Grand Theft Auto VI, Discord, LarpCity, Vodka, LarpMoreBetter, Tequila, and VISE are separate projects or products. Bring your own game and launcher installation.
