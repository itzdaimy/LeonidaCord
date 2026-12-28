# Contributing to LeonidaCord

LeonidaCord follows a LarpCity session and publishes it to Discord. Start with [How it works](documentation/how-it-works.md) to find the code for the launcher, Discord connection, or optional VISE add-on.

## Report a bug

Run `bin\leonidacord-doctor.exe` in your LarpCity folder and choose **Create report ZIP**. Review the report and attach it to a [GitHub issue](https://github.com/itzdaimy/LeonidaCord/issues/new/choose). Include the following details if they are available.

- LeonidaCord version or commit, plus the setup filename you used
- Windows version and LarpCity build from the first line of `BUILD.txt`
- GTA VI build and launcher profile, Series X or Series S
- VISE version if installed, and the `image` and `text` settings if relevant
- Steps to reproduce, what you expected, and what happened
- A short excerpt from the companion or setup log if it shows the failure. See [Troubleshooting](documentation/troubleshooting.md#where-to-find-logs).

Remove personal paths, account details, saves, and game files before posting. For vulnerabilities, follow the [private reporting instructions](SECURITY.md).

## Submit a change

1. Build on Windows x64 with `build.bat`. Use the VISE SDK build as well if your change affects the add-on or bundled installer. See [Building and testing](documentation/building-and-testing.md).
2. Run the relevant checks from the [manual checklist](documentation/building-and-testing.md#manual-checklist). Use a disposable LarpCity folder for setup testing.
3. Update the README and any affected guide if the change alters how people install, configure, or diagnose LeonidaCord.
4. Open a pull request against `main`. Describe the behavior you changed, what you verified, and which versions and profiles you tested.

## Integration expectations

- Keep the base companion usable with stock LarpCity and the build usable without VISE.
- Use LarpCity's `user.ps1` hook. Keep startup failure handling local to the companion so LarpCity can continue launching the game.
- Preserve the runner's original start timestamp across Discord reconnects and activity updates.
- Keep gameplay text opt-in. The add-on should read gameplay through VISE's SDK and send only what the card can show to the companion, never coordinates.
- Preserve user-authored launcher settings, configuration, and unrelated plugins on repair and uninstall.
