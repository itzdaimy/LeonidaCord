# Gameplay text with VISE

The optional VISE add-on adds gameplay text to your Discord card on LarpCity and Vodka. A session can show **Cruising at 45 mph in Vice City** alongside **Wanted 3 stars | Playing as Lucia**. [Configuration](configuration.md)

## Enable gameplay text

1. Run `LeonidaCord-Setup.exe` and select your launcher folder. The bundled installer places `LeonidaCordVise.asi` in LarpCity's `bin\plugins` or Vodka's `plugins` folder and adds `text = off` if the setting is missing.
2. With VISE installed for GTA VI **1.0.2.1**, set `text = on` in `leonidacord.ini` beside LarpCity's `options.ini` or Vodka's `vodka.exe`. [VISE releases](https://github.com/letilav0/VISE/releases)
3. Relaunch GTA VI as usual and load into gameplay. In Vodka, leave native mods and `LeonidaCordVodka.dll` enabled so the mod can start the companion.

Set `text = off` and relaunch GTA VI to hide gameplay fields. When VISE is absent or the sample expires, the card shows the title and any enabled artwork and timer. [Installer and uninstall](installer.md)

## Gameplay states and details

When `text = on`, the companion creates a small shared memory mapping for the runner's process ID. The add-on opens that mapping on a VISE script tick, at most once per second. It skips gameplay queries when the mapping is absent.

The add-on checks read-only loading screen and cutscene flags first. A valid player who is dead or dying gets an **Incapacitated** label. These states omit region, speed, wanted level, and protagonist. Loading labels depend on VISE being able to sample during the transition.

During gameplay, the add-on recognizes driving, riding as a passenger, motorcycles, bicycles, boats, airborne aircraft, and grounded aircraft. It reads speed from the occupied vehicle. On foot it distinguishes standing, walking, running, sprinting, and climbing. In water it distinguishes surface swimming and diving. **Skydiving** uses the game's parachute free-fall flag. The add-on can also identify Jason or Lucia and report up to six wanted stars.

The add-on uses broad boundaries for Vice City, Vice Beach or the Keys, the South Coast, Port Gellhorn, and the Leonida Highlands. Raw coordinates stay in the runner. The shared sample carries the movement state, region, protagonist, wanted level, vehicle speed, and a timestamp. The companion discards samples older than five seconds and continues to accept movement and region from older add-ons. [Sampler](../src/vise_gameplay.cpp) · [Shared sample format](../src/gameplay_activity.h)

## Build and compatibility

Pass the VISE SDK to `build.bat` to compile the add-on. See [Building and testing](https://github.com/itzdaimy/LeonidaCord/blob/main/documentation/building-and-testing.md#build-variants) for the paths and outputs.

The add-on uses the VISE host ABI, script tick capability, and gameplay natives for GTA VI 1.0.2.1. The existing add-on continues to work with VISE v0.6.2 and earlier compatible VISE versions. [VISE v0.6.2 release](https://github.com/letilav0/VISE/releases/tag/v0.6.2)

On Vodka, use the Windows VISE layout with `vise_core.dll` beside `vodka.exe`.

The bundled installer ships an add-on built with the VISE v0.4.0 SDK for ABI 1.1 compatibility. If you build with the v0.6.2 SDK, the resulting add-on requires VISE ABI 1.7 or later within ABI major version 1. [Build workflow](https://github.com/itzdaimy/LeonidaCord/blob/main/.github/workflows/build.yml)

## Attribution

The add-on uses the VISE SDK and adapts VISE's approximate region boundaries from `plugins/vise-menu/src/leonida_landmarks.hpp`. [VISE](https://github.com/letilav0/VISE)

```text
MIT License

Copyright (c) 2026 letilav0

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
