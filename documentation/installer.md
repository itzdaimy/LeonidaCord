# Installer and uninstall

Setup installs LeonidaCord for the current Windows user. It asks for the LarpCity folder that contains both stock launch scripts and checks the runner and startup hook before applying changes.

## Managed files

| Location | Purpose |
| --- | --- |
| `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.exe` | Background companion |
| `%LOCALAPPDATA%\Programs\LeonidaCord\manage-hook.ps1` | Integration tool used by the uninstaller |
| `%LOCALAPPDATA%\Programs\LeonidaCord\larp-install.json` | Records the selected LarpCity folder and which integration files setup manages |
| `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.log` | Companion log, created during a launch |
| `<LarpCity>\user.ps1` | The setup-managed LeonidaCord block and any personal launcher settings |
| `<LarpCity>\leonidacord.ini` | Artwork and gameplay text settings |
| `<LarpCity>\bin\plugins\LeonidaCordVise.asi` | Optional add-on installed by bundled setup, even on stock LarpCity |

Setup uses LarpCity's `user.ps1` hook. The stock launchers, LarpCity's `options.ini`, game archives, saves, and shader cache are outside the installer's managed files.

## Repair, update, or move

Close GTA VI, run setup, and select the same LarpCity folder to repair or update the hook. Setup keeps existing LeonidaCord settings and appends `text = off` if an older INI lacks the setting. If you have moved to another LarpCity folder, choose the new folder in setup. Setup removes the managed hook and add-on from the previous folder. Each folder keeps its own INI, so copy your settings from the previous one if you want to carry them over.

The bundled setup creates `bin\plugins` when needed. It tracks the add-on by SHA-256 and preserves an existing same-named plugin whose contents match neither the prior managed copy nor the new payload. A basic setup run in the same folder can retain an add-on from a previous bundled installation.

## Uninstall

1. Close GTA VI.
2. In Windows **Installed apps**, choose **LeonidaCord** and select **Uninstall**.
3. If you also want to remove your LeonidaCord settings, delete `leonidacord.ini` from the LarpCity folder.

Uninstall removes the managed block in `user.ps1` and keeps your own script content. It can remove `user.ps1` if setup created it and the managed block is all it contains. It removes the managed add-on if its contents still match setup's record, and removes `bin\plugins` if setup created it and it is empty.

## How setup handles file changes

[`LeonidaCord.iss`](../installer/LeonidaCord.iss) runs the PowerShell integration tool in three modes. `Check` validates the stock launchers and checks whether planned files can be staged. `Apply` adds or updates the integration after the companion is installed. `Remove` cleans up using the saved installation state. The [integration tool](../installer/manage-hook.ps1) parses PowerShell tokens to find markers in `user.ps1`. It refuses to modify signed scripts or malformed startup blocks.

The integration tool stages edits beside their destination files and rechecks the originals before replacing them. If a later edit fails, it attempts to restore earlier edits. If it cannot restore a file, setup reports the backup path. See [Troubleshooting](troubleshooting.md#where-to-find-logs) for the setup log.
