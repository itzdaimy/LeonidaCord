# Configuration

LeonidaCord reads `leonidacord.ini` from the selected LarpCity folder beside `options.ini`. Setup creates it when missing. Save edits and relaunch LarpCity to apply them.

```ini
; LeonidaCord
image = cover
; image = cover2
text = off
```

| Setting | Values | Default |
| --- | --- | --- |
| `image` | `cover` or `cover2` | `cover` |
| `text` | `off` or `on` | `off` |

Use plain text or UTF-8. Keys and values are case-sensitive. Lines or trailing text starting with `;` or `#` are comments. If a key appears twice, the last active line wins. An unsupported image key falls back to `cover`. Only `text = on` enables gameplay text.

## Where the artwork comes from

`cover` and `cover2` are artwork keys on LeonidaCord's Discord application (`1580938487501168728`). Discord resolves the selected key when it renders the card. Editing an image in a local folder has no effect on the published artwork.

A fork with its own artwork can register its own Discord application, upload the assets there, and update the application ID in [`src/larp_presence.cpp`](../src/larp_presence.cpp) and the companion mutex in [`installer/LeonidaCord.iss`](../installer/LeonidaCord.iss). Use an independent installer AppId and install directory if the fork needs to install alongside LeonidaCord. See [Building and testing](building-and-testing.md#test-discord-without-the-game) to test an asset key with a different application ID.

## What Discord receives

| Mode | Activity fields |
| --- | --- |
| Default | Game title, session start time, and artwork key |
| Gameplay text enabled and available | The same fields plus a generic session label, or a movement label with an approximate region when detected |

The add-on uses coordinates inside the runner to choose a region. The companion receives only the gameplay state, region, and a local freshness timestamp. The activity sends text such as `Walking in Vice City` or `In a cutscene`. Exact coordinates, mission data, and character identities are outside the activity fields. Discord's activity sharing settings control who can see your activity. [Gameplay text](VISE.md) · [Discord IPC](how-it-works.md#discord-ipc)
