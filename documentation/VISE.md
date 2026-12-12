# Gameplay text with VISE

The optional VISE add-on adds gameplay text to your Discord card, such as **Cycling in Vice City**, **Loading**, or **In a cutscene**. Base Rich Presence works with stock LarpCity.

## Enable gameplay text

1. Run `LeonidaCord-Setup.exe` and select your LarpCity folder. The bundled installer places `LeonidaCordVise.asi` in `bin\plugins` and adds `text = off` if the setting is missing.
2. With VISE installed for GTA VI **1.0.2.1**, set `text = on` in `leonidacord.ini` beside `options.ini`. [VISE releases](https://github.com/letilav0/VISE/releases)
3. Relaunch LarpCity and load into gameplay.

Set `text = off` and relaunch LarpCity to hide the extra line. Stock LarpCity leaves the add-on inactive until VISE is installed. Missing or expired gameplay data leaves the normal title, artwork, and timer. See [Installer and uninstall](https://github.com/itzdaimy/LeonidaCord/blob/main/documentation/installer.md) for plugin cleanup.

## How the line is generated

When `text = on`, the companion creates a small shared memory mapping for the runner's process ID. The add-on opens that mapping on a VISE script tick, at most once per second. It skips gameplay queries when the mapping is absent.

The add-on checks read-only loading screen and cutscene flags first. When either is active, it sends a generic label by itself. These labels depend on VISE being able to sample during the transition.

During gameplay, the add-on checks that the screen is faded in and that a valid player character exists. It distinguishes driving from riding as a passenger and recognizes motorcycles, bicycles, boats, and aircraft from the vehicle class. Aircraft report **Flying** when airborne and **In an aircraft** on the ground. The add-on recognizes swimming and uses on-foot speed to distinguish standing, walking, and running. It compares world coordinates with broad boundaries for Vice City, Vice Beach or the Keys, the South Coast, Port Gellhorn, and the Leonida Highlands. With an unknown region, Discord can show just the movement.

The shared value contains a gameplay state code, a region code, and a timestamp. The companion discards samples older than five seconds and spaces out changes to the activity details. Raw coordinates stay in the runner. See [the add-on source](https://github.com/itzdaimy/LeonidaCord/blob/main/src/vise_gameplay.cpp) and [the shared value format](https://github.com/itzdaimy/LeonidaCord/blob/main/src/gameplay_activity.h).

## Build and compatibility

Pass the VISE SDK to `build.bat` to compile the add-on. See [Building and testing](https://github.com/itzdaimy/LeonidaCord/blob/main/documentation/building-and-testing.md#build-variants) for the paths and outputs.

The add-on uses the VISE host ABI, script tick capability, and gameplay natives for GTA VI 1.0.2.1. When updating that combination, verify that VISE loads the plugin, movement states still match gameplay, and region boundaries still make sense. The base companion only needs the supported LarpCity launch flow.

The add-on previously loaded under VISE 0.4.0 on GTA VI 1.0.2.1 with LarpCity v1.3.1-rc.1 Windows NVIDIA, Series X. Live Discord updates for the expanded labels and loading-screen coverage still need verification.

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
