# Building and testing

## Requirements

- Windows x64, CMake 3.21 or newer on `PATH`, and Visual Studio with **Desktop development with C++**, MSVC, and a Windows SDK. The project uses C++20.
- Inno Setup 6 for installer packaging. `build.bat` checks the standard system and per-user installation paths.
- For the optional add-on, the [VISE SDK](https://github.com/letilav0/VISE) directory containing `include\vise_game.hpp`.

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
| Discord test tool | `bin\build-basic\Release\LeonidaCordPresence.exe` | `bin\build\Release\LeonidaCordPresence.exe` |
| Gameplay add-on | | `bin\build\Release\LeonidaCordVise.asi` |
| Installer | `bin\LeonidaCord-Basic-Setup.exe` | `bin\LeonidaCord-Setup.exe` |

To force a build without VISE even when the sibling SDK exists, configure CMake directly. This builds the executables.

```powershell
cmake -S . -B .\bin\build-basic -A x64 '-DLEONIDACORD_VISE_SDK:PATH='
cmake --build .\bin\build-basic --config Release
```

## Test Discord without the game

Open the Discord desktop app and close any running LeonidaCord session. From the repository root, run the test executable from your build variant.

```powershell
.\bin\build-basic\Release\LeonidaCordPresence.exe 1580938487501168728 cover2 30
```

The arguments are the Discord application ID, artwork key, and duration in seconds. The command should print that the activity was published, then request a clear after 30 seconds. Open your Discord profile to verify the artwork and timer. You can press Ctrl+C to request a clear early. The test tool is a build output and is separate from the installed companion.

## Manual checklist

Use a disposable LarpCity installation for setup tests. Record the LeonidaCord build and setup variant, the LarpCity version from `BUILD.txt`, the Series X or Series S launcher, the GTA VI build, and the VISE version or its absence.

| Area | Verify |
| --- | --- |
| Base presence | Launch each stock profile without VISE. Check the game title, artwork, and elapsed time during startup. Close the game and confirm that the card clears. |
| Reconnect | Start the game before Discord, then open Discord. Restart Discord while the game stays open. Check that the card returns with the original session timer. |
| Artwork | Switch between `cover` and `cover2` and relaunch after each edit. Try an invalid key and confirm it falls back to `cover`. |
| Optional add-on | With a compatible VISE setup, enable `text`, relaunch, and compare the line while walking and driving. Check that missing or stale data clears the line while base presence continues. Set `text = off` and check after relaunch. |
| Setup lifecycle | Install, repair, move to another test folder, and uninstall. Verify the installer manages its own hook and add-on, preserves edits to `leonidacord.ini`, and leaves existing personal script content and other plugins in place. |
| Older settings | Run setup over an INI that contains only the image selection. Check that setup keeps that selection and adds `text = off`. |

## Package a release

The [Build workflow](../.github/workflows/build.yml) runs on pushes to `main`, pull requests, and manual runs. It builds both Windows x64 installers and uploads them together as the `LeonidaCord-Windows-x64` artifact. The bundled build uses the SDK headers pinned to the official VISE v0.4.0 release commit. [VISE v0.4.0](https://github.com/letilav0/VISE/releases/tag/v0.4.0)

Set `AppVersion` in [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss) and run the applicable manual checks before tagging. Push a tag that matches that version, for example `v1.0.2` for `AppVersion=1.0.2`. The [Release workflow](../.github/workflows/release.yml) checks the tag, runs the same build, and attaches both installers to a GitHub Release with generated notes.

Both installers include the project's MIT license and third-party notices. The bundled installer also includes the [VISE notice](VISE.md#attribution) in its installed guide.
