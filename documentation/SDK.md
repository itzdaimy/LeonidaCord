# LeonidaCord SDK

Mods can put their own text and places on the player's Discord card. LeonidaCord listens on the VISE event bus, so Luau scripts and C++ plugins can use it without linking anything. The gameplay add-on needs to be installed and the player needs `text = on`. Nothing happens if LeonidaCord is missing, so your mod can send events without checking first.

- Luau: call `vise.events.emit` and `vise.events.on`. [Example](../sdk/example.luau)
- C++: copy [`sdk/leonidacord.hpp`](../sdk/leonidacord.hpp) next to the VISE SDK headers. It needs C++20 and a VISE SDK with the event bus, such as v1.1.0.

## Set text

Send `leonidacord:presence` with a table or JSON object.

```lua
vise.events.emit("leonidacord:presence", {
    id = "my-casino",
    activity = "Playing blackjack",
    ttl = 30,
})
```

```cpp
#include <leonidacord.hpp>

leonidacord::sdk::setPresence(host, {.id = "my-casino", .activity = "Playing blackjack", .ttlSeconds = 30});
leonidacord::sdk::clearPresence(host, "my-casino");
```

| Field | What it does |
| --- | --- |
| `id` | Required. A stable name for your mod, up to 32 letters, digits, `-`, `_`, or `.`. A new event with the same `id` replaces the previous one. |
| `activity` | Replaces the movement label, such as **Driving**. The location still follows it. |
| `location` | Replaces the location phrase. Include the preposition, as in `at the casino`. |
| `details`, `state` | Replace a whole line on the card. |
| `ttl` | Seconds until the text expires, from 1 to 300. Defaults to 60. Send the event again to keep it. |
| `priority` | From -100 to 100, defaults to 0. The highest priority shows. The latest event wins a tie. |

Send only the `id` to remove your text early. Each text is limited to 128 bytes, and line breaks become spaces. Up to 32 mods can have text at the same time. LeonidaCord hides mod text on loading screens.

## Add a place

Send `leonidacord:area` once. The place stays until the game closes or you remove it by sending only its `id`.

```lua
vise.events.emit("leonidacord:area", {
    id = "my-casino",
    name = "Diamond Casino",
    prefix = "at the",
    points = { { -1406, -698 } },
    radius = 60,
})
```

Use one point with a `radius` in metres for a circle, or 3 to 128 points for a shape. Points are world X and Y coordinates. `prefix` defaults to `in`. Your place shows ahead of the game's neighborhoods, and the smallest one wins if places overlap. LeonidaCord keeps up to 64 places.

## Listen

| Event | When it is sent |
| --- | --- |
| `leonidacord:ready` | Once, when LeonidaCord starts. Send your places from this handler and when your mod loads, so the load order does not matter. |
| `leonidacord:activity` | When the state, place, protagonist, or wanted level changes, at most once per second. |

`leonidacord:ready` carries `version`, currently `1`. `leonidacord:activity` carries `state`, `area`, `city`, `county`, `character`, and `wanted`. Text is empty when a value is unknown. The states are `unknown`, `on_foot`, `walking`, `running`, `sprinting`, `climbing`, `swimming`, `diving`, `skydiving`, `driving`, `motorcycling`, `cycling`, `boating`, `flying`, `grounded_aircraft`, `passenger`, `fighting`, `on_phone`, `indoors`, `loading`, `cutscene`, and `incapacitated`.

## Player control

The text appears on the player's Discord profile, so keep it short and suitable for everyone. Players can set `show_mods = off` to ignore every mod, which also stops `leonidacord:activity`. The companion log names the mod whose text is showing.
