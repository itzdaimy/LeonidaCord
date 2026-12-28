# Gameplay text with VISE

The optional VISE add-on adds gameplay text to your Discord card on LarpCity, Vodka, LarpMoreBetter, and Tequila. A session can show **Cruising at 45 mph in Little Cuba, Vice City** alongside **Wanted 3 stars | Playing as Lucia**. [Configuration](configuration.md)

## Enable gameplay text

1. Run `LeonidaCord-Setup.exe` and select your launcher folder. The bundled installer places `LeonidaCordVise.asi` in the `bin\plugins` folder of LarpCity or LarpMoreBetter, or in the `plugins` folder of Vodka or Tequila, and adds `text = off` if the setting is missing.
2. With VISE v1.1.0 installed for GTA VI **1.0.2.1**, set `text = on` in `leonidacord.ini` beside LarpCity's `options.ini`, Vodka's `vodka.exe`, LarpMoreBetter's `larp-launcher.exe`, or `tequila.exe`. [VISE v1.1.0 release](https://github.com/letilav0/VISE/releases/tag/v1.1.0)
3. Start GTA VI as usual and load into gameplay. In Vodka, leave native mods and `LeonidaCordVodka.dll` enabled so the mod can start the companion. In LarpMoreBetter, leave **Clean Session** off and `LeonidaCord.dll` enabled. In Tequila, keep mods turned on and `LeonidaCord.dll` enabled.

Set `text = off` to hide gameplay fields. When VISE is absent or the sample expires, the card shows the title and any enabled artwork and timer. [Installer and uninstall](installer.md)

## Gameplay states and details

When `text = on`, the companion creates a small shared memory mapping for the runner's process ID. The add-on opens that mapping on a VISE script tick, at most once per second. It skips gameplay queries when the mapping is absent.

The add-on checks read-only loading screen and cutscene flags first. A valid player who is dead or dying gets an **Incapacitated** label. These states omit location, speed, wanted level, and protagonist. Loading labels depend on VISE being able to sample during the transition.

During gameplay, the add-on recognizes driving, riding as a passenger, motorcycles, bicycles, boats, airborne aircraft, and grounded aircraft. It reads speed from the occupied vehicle. On foot it distinguishes standing, walking, running, sprinting, and climbing. In water it distinguishes surface swimming and diving. **Skydiving** uses the game's parachute free-fall flag. The add-on can also identify Jason or Lucia and report up to six wanted stars.

On foot, **In combat** shows during melee fights and for eight seconds after you fire a weapon. **On the phone** and **Inside a building** replace the walking and running labels.

The add-on looks up your position in the map areas from GTA VI 1.0.2.1, which cover neighborhoods, cities and towns, counties, and water. A new area shows once two samples in a row agree, so the card stays steady along a border. Water shows while boating or swimming. In the air the card shows the city below you. Raw coordinates stay in the runner. The shared sample carries the movement state, place names, protagonist, wanted level, vehicle speed, text from [other mods](https://github.com/itzdaimy/LeonidaCord/blob/main/documentation/SDK.md), and a timestamp. The companion discards samples older than five seconds and continues to accept movement and rough regions from older add-ons. [Sampler](../src/vise_gameplay.cpp) · [Shared sample format](../src/gameplay_activity.h) · [Map areas](../src/areas.cpp)

## Build and compatibility

Pass the VISE SDK to `build.bat` to compile the add-on. See [Building and testing](https://github.com/itzdaimy/LeonidaCord/blob/main/documentation/building-and-testing.md#build-variants) for the paths and outputs.

The bundled installer ships the add-on built with the VISE v1.1.0 SDK. The add-on requires VISE v0.9.0 or newer, which provides ABI 1.10 within ABI major version 1, script tick support, and gameplay natives for GTA VI 1.0.2.1. [Build workflow](https://github.com/itzdaimy/LeonidaCord/blob/main/.github/workflows/build.yml)

On Vodka, use the Windows VISE layout with `vise_core.dll` beside `vodka.exe`. On LarpMoreBetter, install VISE from the **Mods** tab. On Tequila, install VISE v1.1.0 or newer beside `tequila.exe`, not in the `native` folder. Classic and Native both use that copy.

## Attribution

The add-on uses the VISE SDK and adapts VISE's approximate region boundaries from `plugins/vise-menu/src/leonida_landmarks.hpp` for samples sent to older companions. [VISE](https://github.com/letilav0/VISE)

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
