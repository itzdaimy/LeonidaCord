# Troubleshooting

| Symptom | What to check |
| --- | --- |
| Setup asks for a different folder | Select the LarpCity folder with `series-x.cmd`, `series-s.cmd`, `bin\launch.ps1`, and `bin\larp.exe`. |
| Setup says the launchers lack the expected hook | Try the stock LarpCity v1.3.1-rc.1 Windows NVIDIA launchers. Setup expects both profiles to use the `user.ps1` hook before starting the runner. |
| No activity shows in Discord | Open the desktop app and check activity sharing. Start the game with `series-x.cmd` or `series-s.cmd` from the folder you selected in setup. The companion log shows whether it attached to the runner and whether Discord acknowledged the activity. |
| The game opens, but there's no companion log | Confirm the LeonidaCord block is present in the selected folder's `user.ps1`. Close the game and rerun setup for that folder if the block is missing. |
| The selected image did not apply | Check that you edited the selected LarpCity folder's `leonidacord.ini`. Leave one active `image` line and relaunch LarpCity. Valid keys are `cover` and `cover2`. |
| `text` is missing from an older INI | Rerun current setup with the same LarpCity folder selected. It appends the missing setting and keeps existing choices. |
| The add-on is missing from `bin\plugins` | Check the installer filename. `LeonidaCord-Setup.exe` includes the add-on. `LeonidaCord-Basic-Setup.exe` provides the base companion. |
| Base presence works but the gameplay line is missing | Check for `bin\plugins\LeonidaCordVise.asi`, a working VISE install, and `text = on`. Relaunch and load into gameplay. See [Gameplay text with VISE](VISE.md). |
| Setup cannot update `user.ps1` or another integration file | Close GTA VI, close any editor holding the file open, and read the first error in the setup log. For a syntax error in a custom hook, correct that script and rerun setup. |

## Where to find logs

- The companion writes to `%LOCALAPPDATA%\Programs\LeonidaCord\LeonidaCord.log`. Look for **Attached to runner**, **Discord acknowledged Rich Presence**, or **Discord RPC unavailable**.
- Inno Setup enables logging. Open `%TEMP%` and look for the setup log from the time of your install attempt. To choose a log file yourself, pass `/LOG="C:\path\to\LeonidaCord-Setup.log"` to setup.
- Setup logs may contain full local paths. Share only relevant lines and remove personal information when filing an [issue](../CONTRIBUTING.md#report-a-bug).
