# How LeonidaCord works

LeonidaCord follows the lifetime of the Windows process that runs GTA VI. Discord presence can start while the game is loading because the timer begins when the runner starts.

```mermaid
flowchart TD
    Launcher["Stock LarpCity launcher"] --> Runner["LarpCity runner"]
    Launcher -->|user.ps1| Companion["LeonidaCord companion"]
    Runner -->|Process lifetime| Companion
    Runner --> Plugin["Optional VISE add-on"]
    Plugin -->|Gameplay sample| Companion
    Companion -->|Named pipe| Discord["Discord desktop"]
```

## From launch to exit

1. Both stock launcher profiles run `bin\launch.ps1`. The script runs the local `user.ps1` hook before it starts `bin\larp.exe`.
2. The LeonidaCord block in `user.ps1` passes the launcher PID and expected runner path to the background companion.
3. The companion reads the launcher's creation time through Windows and waits up to 20 seconds for its direct child `larp.exe`. The child's executable path must match the selected LarpCity installation. Its creation time must be on or after the launcher's.
4. A Windows mutex allows one companion to manage presence per Windows session. The companion reads `leonidacord.ini` and uses the matched runner's creation time as the start of the activity.
5. While the runner is alive, the companion publishes activity and retries when Discord is unavailable. It checks `leonidacord.ini` every second and applies changes to the running session. Reconnects and gameplay text updates reuse the runner's original start timestamp.
6. When the runner exits, the companion requests an activity clear if it has an open, ready Discord connection, briefly processes replies, and exits.

Vodka loads `LeonidaCordVodka.dll` for game execution through its native mod loader. The DLL starts the companion with the runner's PID, creation time, and executable path. The companion verifies that process and uses the same Discord session lifecycle, including gameplay samples from the optional VISE add-on when `text = on`. [Vodka launch code](https://github.com/skuza-oss/vodka/blob/v0.7.6/apps/larp/src/main.rs#L345-L360)

LarpMoreBetter uses the same DLL, installed as `mods\LeonidaCord.dll`. Its runner is `bin\larp.exe` or a CPU-specific build such as `bin\larp-znver5.exe`, and it loads every DLL in the root `mods` folder just before the game starts. The companion reads `leonidacord.ini` from the folder above `bin`. The launcher keeps the runner and its child processes in one Windows job and closes it when the game exits, so the companion can be stopped before it logs the end of the session. Discord drops the activity when the pipe closes. [LarpMoreBetter mod loader](https://github.com/larp-more-better/larp-more-better/blob/v0.8.1/apps/larp/src/mods.rs)

Tequila also uses that DLL as `mods\LeonidaCord.dll`. Classic runs the game in `tequila.exe`. Native runs it in `native\tequila.exe`, which starts without the `run` arguments, so the DLL recognizes Tequila by its runner name. Both load the `mods` folder beside the main `tequila.exe` and only for a game session, which keeps shader preparation off Discord. The companion reads `leonidacord.ini` from the main folder in both modes. When the game restarts itself, the new companion waits up to five seconds for the previous one to finish. [Classic mod loader](https://github.com/recompdev/tequila/blob/v0.8.1/apps/larp/src/mods.rs) · [Native mod loader](https://github.com/recompdev/tequila/blob/v0.8.1/native/crates/tequila-pc/src/mods.rs)

## Discord IPC

The companion opens one of Discord's local named pipes, `\\.\pipe\discord-ipc-0` through `discord-ipc-9`. It sends the public Discord application ID in the handshake, waits for `READY`, and publishes with `SET_ACTIVITY`. The activity contains the game name and can include artwork, a small icon, a start timestamp, and the `details` and `state` gameplay fields. The [Discord test tool](building-and-testing.md#test-discord-without-the-game) uses the same IPC implementation. [Discord RPC reference](https://github.com/discord/discord-api-docs/blob/main/developers/topics/rpc.mdx#set_activity)

Activity responses are matched by nonce. The companion allows up to 10 seconds for a publish acknowledgement, retries unavailable publishes after 5 seconds, and refreshes an acknowledged activity after 15 seconds. The IPC connection also answers pings and handles pipe closure. A clear request uses `SET_ACTIVITY` with the companion's process ID and omits the activity body.

## Source map

| File | Responsibility |
| --- | --- |
| [`scripts/larp-user.ps1`](../scripts/larp-user.ps1) | Startup block embedded in the selected runner's `user.ps1` |
| [`src/larp_presence.cpp`](../src/larp_presence.cpp) | Runner identity and presence lifecycle |
| [`src/presence_settings.cpp`](../src/presence_settings.cpp) | INI validation and gameplay text formatting |
| [`src/vodka_mod.cpp`](../src/vodka_mod.cpp) | Native mod for Vodka, LarpMoreBetter, and Tequila that starts the companion |
| [`src/discord_presence.cpp`](../src/discord_presence.cpp) | Discord IPC framing, handshake, publish acknowledgement, and clear |
| [`src/presence.cpp`](../src/presence.cpp) | Console tool for testing Discord independently |
| [`src/vise_gameplay.cpp`](../src/vise_gameplay.cpp) | VISE tick callback and read-only gameplay sampling |
| [`src/areas.cpp`](../src/areas.cpp) | Location lookup in the generated map areas and places from mods |
| [`src/mod_events.cpp`](../src/mod_events.cpp) | Events from and to other mods |
| [`src/gameplay_activity.h`](../src/gameplay_activity.h) | Shared memory format and stale sample detection |
| [`sdk/leonidacord.hpp`](../sdk/leonidacord.hpp) | C++ header for other mods |
| [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss) | Inno Setup wizard, payload, and uninstall entry |
| [`installer/manage-hook.ps1`](../installer/manage-hook.ps1) | Setup preflight, file updates, and integration cleanup |
