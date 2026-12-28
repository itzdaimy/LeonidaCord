# Building and testing

## Requirements

- Windows x64, CMake 3.21 or newer on `PATH`, and Visual Studio with **Desktop development with C++**, MSVC, and a Windows SDK. The project uses C++20.
- Inno Setup 6 for installer packaging. `build.bat` checks the standard system and per-user installation paths.
- For the optional add-on, the [VISE v1.1.0 Developer SDK](https://github.com/letilav0/VISE/releases/tag/v1.1.0) directory containing `include\vise_game.hpp`.

The companion and the test tool build with the Windows SDK and the C++ standard library. The build needs neither a Discord SDK nor LarpCity or game files.

## Build variants

Run the build from the repository root.

```powershell
# Builds without VISE on a checkout with no sibling GTAVI+ SDK.
.\build.bat

# Builds with the optional add-on.
.\build.bat "C:\path\to\VISE\sdk"
```

With no argument, the batch file uses `..\GTAVI+\vise\sdk` if it finds `include\vise_game.hpp` there. It builds Release for x64. If Inno Setup is unavailable, the script builds the binaries and skips installer packaging.

| Output | Basic build | Build with VISE SDK |
| --- | --- | --- |
| Background companion | `bin\build-basic\Release\LeonidaCord.exe` | `bin\build\Release\LeonidaCord.exe` |
| Vodka, LarpMoreBetter, and Tequila mod | `bin\build-basic\Release\LeonidaCordVodka.dll` | `bin\build\Release\LeonidaCordVodka.dll` |
| Discord test tool | `bin\build-basic\Release\LeonidaCordPresence.exe` | `bin\build\Release\LeonidaCordPresence.exe` |
| Doctor | `bin\build-basic\Release\leonidacord-doctor.exe` | `bin\build\Release\leonidacord-doctor.exe` |
| Gameplay add-on | | `bin\build\Release\LeonidaCordVise.asi` |
| Installer | `bin\LeonidaCord-Basic-Setup.exe` | `bin\LeonidaCord-Setup.exe` |

To force a build without VISE even when the sibling SDK exists, configure CMake directly. This builds the executables.

```powershell
cmake -S . -B .\bin\build-basic -A x64 '-DLEONIDACORD_VISE_SDK:PATH='
cmake --build .\bin\build-basic --config Release
```

## Update the map areas

`src/area_data.h` is generated from GTA VI 1.0.2.1. Use [RPFViewer](https://github.com/itzdaimy/RPFViewer-VI) to export each `map_regions*/all` file in `levels.rpf\levels\americas\gameshapes\americascommon.rpf` as XML, and extract `global` from `data.rpf\data\lang\american_final.rpf`. Then run the generator.

```powershell
python scripts\generate-areas.py C:\path\to\regions C:\path\to\global src\area_data.h
```

## Test Discord without the game

Open the Discord desktop app and close any running LeonidaCord session. From the repository root, run the test executable from your build variant.

```powershell
.\bin\build-basic\Release\LeonidaCordPresence.exe 1580938487501168728 cover2 30
```

The arguments are the Discord application ID, artwork key or image URL, and duration in seconds. Pass `-` for the application's default artwork. The command should report a publish and request a clear after 30 seconds. Open your Discord profile to verify the artwork and timer. Press Ctrl+C to clear early.

## Manual checklist

Use disposable launcher installations for setup tests. Record the LeonidaCord build and setup variant, the LarpCity build from `BUILD.txt` or the Vodka, LarpMoreBetter, or Tequila version, the Series X or Series S profile, the GTA VI build, and the VISE version or its absence.

| Area | Verify |
| --- | --- |
| Base presence | Launch each stock profile without VISE. Check the game title, artwork, and elapsed time during startup. Close the game and confirm that the card clears. |
| Reconnect | Start the game before Discord, then open Discord. Restart Discord while the game stays open. Check that the card returns with the original session timer. |
| Game Profile and artwork | Switch `console` between `xbox` and `ps5` while playing and check that the card follows within a few seconds. Check the icon, the small badge with `text = on`, and click the game title. Then set `game_profile = off` and verify the standard LeonidaCord card. |
| Optional add-on | With a compatible VISE setup, enable `text` and compare the line while walking and driving. Compare the location with the in-game map in several neighborhoods, on water, and in the air. Fire a weapon, use the phone, and enter a building. Check that missing or stale data clears the line while base presence continues. Set `text = off` and check that the line disappears. |
| Setup lifecycle | Install, repair, move to another test folder, and uninstall. Verify the installer manages its own hook and add-on, preserves edits to `leonidacord.ini`, and leaves existing personal script content and other plugins in place. |
| Vodka | Select Vodka alone, then select both launchers with separate folders. In a disposable Vodka installation, check that shader preparation leaves Discord idle, Play starts presence, and quitting clears it. Disable the mod in Vodka and verify that reinstall preserves the disabled state and uninstall removes the managed files. |
| LarpMoreBetter | In a disposable copy, press Play and check that presence starts and clears on exit. Disable the mod and the add-on in the **Mods** tab, rerun Setup, and verify that both stay disabled. Turn on **Clean Session** and check that Doctor reports it. Uninstall and verify that other mods remain. |
| Tequila | In a disposable copy, play once in Classic and once in Native. Check that preparing shaders leaves Discord idle and that the card starts and clears with the game. Restart the game from the F1 menu and check that the card returns. Disable the mod in the **Mods** page, rerun Setup, and verify that it stays in `mods\disabled`. |
| Doctor | Run Doctor in `Larp\bin` and beside `vodka.exe`, `larp-launcher.exe`, and `tequila.exe`. Check diagnostics, repair a managed test file, test Discord, and open the report ZIP. Restore default settings and confirm the backup matches the previous INI. |
| Older settings | Run setup over a customized INI and check that it appends the missing options and explanations after the original contents. Verify that an existing `text = on` or `text = off` choice still applies. Rerun setup and verify that the INI is byte-for-byte identical. |

## Package a release

The [Build workflow](../.github/workflows/build.yml) runs on pushes to `main`, pull requests, and manual runs. It builds both Windows x64 installers and uploads them together as the `LeonidaCord-Windows-x64` artifact. GitHub Actions uses the pinned VISE v1.1.0 SDK headers to compile the add-on included in the bundled installer. [VISE v1.1.0 release](https://github.com/letilav0/VISE/releases/tag/v1.1.0)

Set `AppVersion` in [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss) and run the applicable manual checks before tagging. Give the release a matching level-two heading in [`CHANGELOG.md`](../CHANGELOG.md), such as `## v1.0.4 (2026-12-13)`, and push the matching tag `v1.0.4`. The [Release workflow](../.github/workflows/release.yml) reads that section from the tagged commit and attaches both installers to the GitHub release.

The same workflow then updates the [GTA 6 Mods page](https://gta6mods.site/mod/2) with the bundled installer, the changelog section, and the texts in [`.gta6mods`](../.gta6mods). Edit the description and install guide there, since each release replaces the text on the site. If only that job fails, choose **Re-run failed jobs** in GitHub Actions. [Publishing docs](https://gta6mods.site/docs)

Both installers include the project's MIT license and third-party notices. The bundled installer also includes the [VISE notice](VISE.md#attribution) in its installed guide.
