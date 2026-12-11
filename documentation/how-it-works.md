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
2. The LeonidaCord block in `user.ps1` launches the companion in the background. It passes the launcher's process ID, the launcher's creation time, and the expected path to the runner.
3. The companion checks that the original launcher is still alive and waits up to 20 seconds for its direct child `larp.exe`. The child's executable path must match the selected LarpCity installation. Its creation time must be on or after the launcher's. A runner from another LarpCity session won't match.
4. A Windows mutex allows one companion to manage presence per Windows session. The companion reads `leonidacord.ini` and uses the matched runner's creation time as the start of the activity.
5. While the runner is alive, the companion publishes activity and retries when Discord is unavailable. Reconnects and gameplay text updates reuse the runner's original start timestamp.
6. When the runner exits, the companion requests an activity clear if it has an open, ready Discord connection, briefly processes replies, and exits.

## Discord IPC

The companion opens one of Discord's local named pipes, `\\.\pipe\discord-ipc-0` through `discord-ipc-9`. It sends the public Discord application ID in the handshake, waits for `READY`, and publishes with `SET_ACTIVITY`. The activity contains the game name, the runner start timestamp, the artwork key, and a `details` string when gameplay text is available. The [Discord test tool](building-and-testing.md#test-discord-without-the-game) uses the same IPC implementation as the companion.

Activity responses are matched by nonce. The companion allows up to 10 seconds for a publish acknowledgement, retries unavailable publishes after 5 seconds, and refreshes an acknowledged activity after 15 seconds. The IPC connection also answers pings and handles pipe closure. A clear request uses `SET_ACTIVITY` with the companion's process ID and omits the activity body.

## Source map

| File | Responsibility |
| --- | --- |
| [`scripts/larp-user.ps1`](../scripts/larp-user.ps1) | Startup block embedded in the selected runner's `user.ps1` |
| [`src/larp_presence.cpp`](../src/larp_presence.cpp) | Runner identity, settings, session lifecycle, and optional gameplay text |
| [`src/discord_presence.cpp`](../src/discord_presence.cpp) | Discord IPC framing, handshake, publish acknowledgement, and clear |
| [`src/presence.cpp`](../src/presence.cpp) | Console tool for testing Discord independently |
| [`src/vise_gameplay.cpp`](../src/vise_gameplay.cpp) | VISE tick callback and read-only gameplay sampling |
| [`src/gameplay_activity.h`](../src/gameplay_activity.h) | Shared memory format and stale sample detection |
| [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss) | Inno Setup wizard, payload, and uninstall entry |
| [`installer/manage-hook.ps1`](../installer/manage-hook.ps1) | Setup preflight, file updates, and integration cleanup |
