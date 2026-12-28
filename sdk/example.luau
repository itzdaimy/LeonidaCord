--!strict

local casino = { x = -1406, y = -698, radius = 60 }

local function add_casino()
    vise.events.emit("leonidacord:area", {
        id = "my-casino",
        name = "Diamond Casino",
        prefix = "at the",
        points = { { casino.x, casino.y } },
        radius = casino.radius,
    })
end

local function show_blackjack()
    vise.events.emit("leonidacord:presence", {
        id = "my-casino",
        activity = "Playing blackjack",
        ttl = 30,
    })
end

local function stop_blackjack()
    vise.events.emit("leonidacord:presence", { id = "my-casino" })
end

vise.events.on("leonidacord:ready", add_casino)
add_casino()

vise.events.on("leonidacord:activity", function(activity)
    vise.log(`{activity.character} is in {activity.area}, {activity.city}`)
end)

return {
    show_blackjack = show_blackjack,
    stop_blackjack = stop_blackjack,
}
