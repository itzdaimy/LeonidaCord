# <img src="documentation/images/Logo.png" alt="" width="48" height="48" align="middle"> LeonidaCord

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

LeonidaCord shows Grand Theft Auto VI on your Discord profile when you play through LarpCity on Windows. Set it up once, then use your usual Series X or Series S launcher. Discord shows the game title, artwork, and how long you've been playing.

- Starts in the background with LarpCity and clears its activity when the game closes.
- Restores the same session timer if you restart Discord while playing.
- Lets you switch between two images in `leonidacord.ini`.
- Can show an extra line such as **Driving in Vice City** with the optional VISE add-on.

## Discord preview

| Artwork options | Optional gameplay text |
| --- | --- |
| ![Discord activity with the default GTA VI cover artwork](documentation/images/showcase/cover1.png) | ![Discord activity showing Driving in Vice City](documentation/images/showcase/driving_vc.png) |
| ![Discord activity with the alternate VI logo artwork](documentation/images/showcase/cover2.png) | ![Discord activity showing Walking in Vice City](documentation/images/showcase/walking_vc.png) |

## Requirements

- Windows x64 and the Discord desktop app.
- A working [LarpCity](https://github.com/larpcity/larp/releases) installation with its stock `series-x.cmd` and `series-s.cmd` launchers. The reference setup is LarpCity **v1.3.1-rc.1 Windows NVIDIA** with GTA VI **1.0.2.1**.
- For gameplay text, use the bundled setup with VISE and GTA VI **1.0.2.1**. See [VISE compatibility](documentation/VISE.md#build-and-compatibility) for tested versions.

## Install

1. Get a setup from [Releases](https://github.com/itzdaimy/LeonidaCord/releases) when one is available, or [build it yourself](documentation/building-and-testing.md).
2. Close GTA VI, run setup, and choose the LarpCity folder that contains `series-x.cmd` and `series-s.cmd`.
3. Open Discord and launch GTA VI with either of those scripts. Make sure Discord's activity sharing is enabled if you want others to see your card.

| Setup | What it installs |
| --- | --- |
| `LeonidaCord-Setup.exe` | Rich Presence and the optional gameplay add-on. Stock LarpCity can use this installer too. |
| `LeonidaCord-Basic-Setup.exe` | Rich Presence with the game title, artwork, and elapsed time. |

## Settings

Edit `leonidacord.ini` in your LarpCity folder, beside `options.ini`. Save the file and relaunch the game to apply changes.

```ini
; Discord artwork
image = cover
; image = cover2

; Optional gameplay text
text = off
```

To switch artwork, move the semicolon from `image = cover2` to `image = cover`. Set `text = on` to show movement and an approximate region when VISE provides gameplay data. [Configuration](documentation/configuration.md) · [Gameplay text](documentation/VISE.md)

## Update or uninstall

Close GTA VI and run setup again to update, repair, or point LeonidaCord at a new LarpCity folder. To remove it, uninstall **LeonidaCord** from Windows **Installed apps**. Setup keeps your `leonidacord.ini` and your own launcher settings. See [Installer and uninstall](documentation/installer.md) for what setup manages.

## Build from source

Use Windows x64 with CMake 3.21 or newer and Visual Studio's **Desktop development with C++** workload. Install Inno Setup 6 if you want to produce a setup executable.

```powershell
.\build.bat
```

An SDK-free build produces the companion and a standalone Discord test tool. Pass the VISE SDK folder to build the gameplay add-on and bundled setup. See [Building and testing](documentation/building-and-testing.md) for toolchain details and output paths.

## Documentation

| Page | What it covers |
| --- | --- |
| [How it works](documentation/how-it-works.md) | LarpCity startup, session detection, and Discord IPC |
| [Configuration](documentation/configuration.md) | Artwork, gameplay text, and what the activity shares |
| [Installer and uninstall](documentation/installer.md) | File locations, updates, folder moves, and cleanup |
| [Gameplay text with VISE](documentation/VISE.md) | The optional add-on, compatibility, and movement and region detection |
| [Building and testing](documentation/building-and-testing.md) | Build variants, the Discord test tool, and release checks |
| [Troubleshooting](documentation/troubleshooting.md) | Missing presence, artwork, gameplay text, and setup errors |
| [Changelog](CHANGELOG.md) | Changes by version |

See [Contributing](CONTRIBUTING.md) to report bugs or propose changes. Use [Security](SECURITY.md) for private vulnerability reports.

## License

LeonidaCord's original code is available under the [MIT License](LICENSE). See [Third-party notices](THIRD_PARTY_NOTICES.md) for VISE attribution and artwork.

LeonidaCord is an independent project. Grand Theft Auto VI, Discord, LarpCity, and VISE are separate projects or products. Bring your own game and LarpCity installation.
