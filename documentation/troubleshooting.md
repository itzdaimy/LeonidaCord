# Troubleshooting

## LeonidaCord Doctor

Double-click `bin\leonidacord-doctor.exe` in your LarpCity folder or `leonidacord-doctor.exe` beside `vodka.exe`, `larp-launcher.exe`, or `tequila.exe`. Doctor checks the LarpCity hook or the startup mod, the companion, settings, VISE files when relevant, and the local Discord connection. Check your profile to see how Discord displays the activity.

- **Test Discord** publishes a test card using the selected Game Profile and artwork settings for eight seconds, then clears it. Close GTA VI before running the test.
- **Repair** restores the companion, the selected launcher's managed integration, and the optional add-on from the installed setup. It adds missing settings and keeps existing choices. Close GTA VI before running Repair.
- **Restore default settings** replaces the selected launcher's `leonidacord.ini` with the installer defaults. Confirm the reset in Doctor. It saves the previous INI beside it as a timestamped `.bak` file. To recover your choices, copy the backup over `leonidacord.ini`.
- **Create report ZIP** saves a local ZIP and prints the path and the GitHub issue link. It includes check results and recognized companion events. Review it, describe what happened, and attach it to a [GitHub issue](https://github.com/itzdaimy/LeonidaCord/issues/new/choose).

## Common symptoms

| Symptom | What to check |
| --- | --- |
| Setup asks for a different folder | Select the LarpCity folder with `series-x.cmd`, `series-s.cmd`, `bin\launch.ps1`, and `bin\larp.exe`. |
| Setup says the launchers lack the expected hook | Use the stock Windows LarpCity launchers from your installation. Setup expects both profiles to use the `user.ps1` hook before starting the runner. |
| No activity shows in Discord | Open the desktop app and check activity sharing. Start the game with `series-x.cmd` or `series-s.cmd` from the folder you selected in setup. The companion log shows whether it attached to the runner and whether Discord acknowledged the activity. |
| The game opens, but there's no companion log | Confirm the LeonidaCord block is present in the selected folder's `user.ps1`. Close the game and rerun setup for that folder if the block is missing. |
| LarpMoreBetter starts the game, but no activity shows | Turn off **Clean Session** in the **Mods** tab and check that `LeonidaCord.dll` is enabled there. `logs\play.log.err` lists each mod the runner loaded. |
| Tequila starts the game, but no activity shows | In the **Mods** page, turn mods on and check that `LeonidaCord.dll` is enabled. If `LARP_NO_MODS=1` is set in Windows, remove it. |
| Discord shows two GTA VI cards with Tequila | Turn off **Discord Rich Presence** in Tequila under **Settings > Game & Paths**. |
| Tequila runs a little slower with LeonidaCord | Tequila turns off its job-system CPU hooks while any mod is loaded. If LeonidaCord is your only mod, you can set the environment variable `LARP_MODS_KEEP_JOB_HOOKS=1` to keep them. [Tequila mods guide](https://github.com/recompdev/tequila/blob/v0.8.1/docs/mods.md) |
| The console artwork did not apply | Check that you edited `leonidacord.ini` in the folder for the launcher you use. Set `game_profile = on` and choose `console = xbox` or `console = ps5`. |
| `text` is missing from an older INI | Rerun bundled setup with the same launcher folder selected. It appends the missing setting and keeps existing choices. |
| The gameplay add-on is missing | Run `LeonidaCord-Setup.exe` to install the add-on. `LeonidaCord-Basic-Setup.exe` provides the base companion. |
| Base presence works but the gameplay line is missing | Check for `LeonidaCordVise.asi` in `bin\plugins` for LarpCity and LarpMoreBetter or `plugins` for Vodka and Tequila, VISE v0.9.0 or newer, and `text = on`. Load into gameplay. See [Gameplay text with VISE](VISE.md). |
| The card shows text you did not expect | Another mod may have set it. `LeonidaCord.log` names the mod. Set `show_mods = off` to ignore mods. |
| Setup cannot update `user.ps1` or another integration file | Close GTA VI, close any editor holding the file open, and read the first error in the setup log. For a syntax error in a custom hook, correct that script and rerun setup. |

## Where to find logs

- The companion writes to `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.log`. Look for **Attached to runner**, **Discord acknowledged Rich Presence**, or **Discord RPC unavailable**.
- Inno Setup enables logging. Open `%TEMP%` and look for the setup log from the time of your install attempt. To choose a log file yourself, pass `/LOG="C:\path\to\LeonidaCord-Setup.log"` to setup.
- Setup logs may contain full local paths. Share only relevant lines and remove personal information when filing an [issue](../CONTRIBUTING.md#report-a-bug).
