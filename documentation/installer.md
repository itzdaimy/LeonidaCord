# Installer and uninstall

Setup installs LeonidaCord for the current Windows user. Select **Larp**, **Vodka**, **LarpMoreBetter**, **Tequila**, or any combination, then choose the installation folder for each selected launcher. For Larp, select the folder containing `series-x.cmd` and `series-s.cmd`. For Vodka, select the folder containing `vodka.exe` and `vodka-launcher.exe`. For LarpMoreBetter, select the folder containing `larp-launcher.exe`. For Tequila, select the folder containing `tequila.exe` and `tequila-launcher.exe`, not the `native` folder inside it.

## Managed files

| Location | Purpose |
| --- | --- |
| `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.exe` | Background companion |
| `%LOCALAPPDATA%\Programs\LeonidaCord\manage-hook.ps1` | Integration tool used by the uninstaller |
| `%LOCALAPPDATA%\Programs\LeonidaCord\larp-install.json` | Records the selected LarpCity folder and which integration files setup manages |
| `%LOCALAPPDATA%\Programs\LeonidaCord\vodka-install.json` | Records the selected Vodka folder and its managed files |
| `%LOCALAPPDATA%\Programs\LeonidaCord\lmb-install.json` | Records the selected LarpMoreBetter folder and its managed files |
| `%LOCALAPPDATA%\Programs\LeonidaCord\tequila-install.json` | Records the selected Tequila folder and its managed files |
| `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.log` | Companion log, created during a launch |
| `%LOCALAPPDATA%\Programs\LeonidaCord\leonidacord.example.ini` | Full [configuration example](../installer/leonidacord.example.ini) with defaults and instructions |
| `%LOCALAPPDATA%\Programs\LeonidaCord\repair\` | Local copies of the files the doctor can restore |
| `<LarpCity>\user.ps1` | The setup-managed LeonidaCord block and any personal launcher settings |
| `<LarpCity>\leonidacord.ini` | Artwork and gameplay text settings |
| `<LarpCity>\bin\leonidacord-doctor.exe` | Console diagnostics, repair, Discord test, and support reports |
| `<LarpCity>\bin\plugins\LeonidaCordVise.asi` | Optional add-on installed by bundled setup, even on stock LarpCity |
| `<Vodka>\mods\LeonidaCordVodka.dll` | Native mod that starts the companion when you press Play |
| `<Vodka>\mods\LeonidaCordVodka.ini` | Setup-managed location of the companion |
| `<Vodka>\leonidacord-doctor.exe` | Console diagnostics, repair, Discord test, and support reports |
| `<Vodka>\plugins\LeonidaCordVise.asi` | Optional gameplay add-on for VISE, installed by bundled setup |
| `<Vodka>\leonidacord.ini` | Artwork and gameplay text settings |
| `<LarpMoreBetter>\mods\LeonidaCord.dll` | Native mod that starts the companion when you press Play |
| `<LarpMoreBetter>\mods\LeonidaCord.ini` | Setup-managed location of the companion |
| `<LarpMoreBetter>\leonidacord-doctor.exe` | Console diagnostics, repair, Discord test, and support reports |
| `<LarpMoreBetter>\bin\plugins\LeonidaCordVise.asi` | Optional gameplay add-on for VISE, installed by bundled setup |
| `<LarpMoreBetter>\leonidacord.ini` | Artwork and gameplay text settings |
| `<Tequila>\mods\LeonidaCord.dll` | Native mod that starts the companion in Classic and Native |
| `<Tequila>\mods\LeonidaCord.ini` | Setup-managed location of the companion |
| `<Tequila>\leonidacord-doctor.exe` | Console diagnostics, repair, Discord test, and support reports |
| `<Tequila>\plugins\LeonidaCordVise.asi` | Optional gameplay add-on for VISE, installed by bundled setup |
| `<Tequila>\leonidacord.ini` | Artwork and gameplay text settings |

Setup uses LarpCity's `user.ps1` hook. The stock launchers, LarpCity's `options.ini`, game archives, saves, and shader cache are outside the installer's managed files.

## Repair, update, or move

Close GTA VI and run **Repair** in the doctor to restore LeonidaCord in the same folder. To update LeonidaCord or move either integration, run Setup. Setup removes its managed files from the previous launcher folder. Each launcher folder keeps its own INI. [LeonidaCord Doctor](troubleshooting.md#leonidacord-doctor)

The bundled setup creates `bin\plugins` when needed. It tracks the add-on by SHA-256 and preserves an existing same-named plugin whose contents match neither the prior managed copy nor the new payload. A basic setup run in the same folder can retain an add-on from a previous bundled installation.

The mod appears in the **Mods** page of Vodka and Tequila and in LarpMoreBetter's **Mods** tab, where you can enable or disable it. Setup and Doctor preserve that choice, including a gameplay add-on you disabled in LarpMoreBetter. Tequila moves a disabled mod to `mods\disabled`, and Setup updates it there. LarpMoreBetter's updater leaves these files in place. If you extract a new release into a fresh folder, rerun Setup and select that folder. Clear a launcher checkbox when rerunning Setup to remove its integration.

## Uninstall

1. Close GTA VI and LeonidaCord Doctor.
2. In Windows **Installed apps**, choose **LeonidaCord** and select **Uninstall**.
3. If you also want to remove your LeonidaCord settings, delete `leonidacord.ini` from each launcher folder.

Uninstall removes the managed block in `user.ps1` and keeps your own script content. It can remove `user.ps1` if setup created it and the managed block is all it contains. It removes the doctor and add-on if their contents still match setup's record, and removes `bin\plugins` if setup created it and it is empty.

For Vodka, uninstall removes Doctor, the startup DLL, its companion-path INI, and the optional gameplay add-on when they match setup's record. It removes `mods` and `plugins` if setup created them and they are empty. LarpMoreBetter is cleaned up the same way, with the add-on in `bin\plugins`. Tequila uses the same folders as Vodka. A copy you took out with **Remove** in Tequila stays in `mods\removed`.

## How setup handles file changes

[`LeonidaCord.iss`](../installer/LeonidaCord.iss) runs the PowerShell integration tool to check planned edits, apply them, and uninstall. The doctor uses the same [integration tool](../installer/manage-hook.ps1) to inspect the launchers and repair the selected folder. It parses PowerShell tokens to find markers in `user.ps1` and refuses to modify signed scripts or malformed startup blocks.

The integration tool stages edits beside their destination files and rechecks the originals before replacing them. If a later edit fails, it attempts to restore earlier edits. If it cannot restore a file, setup reports the backup path. See [Troubleshooting](troubleshooting.md#where-to-find-logs) for the setup log.
