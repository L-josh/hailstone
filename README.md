# Hailstone

Summons, portals and food for World of Warcraft: Forever.

- **Travel:** pick a place on the map, then a Warlock.
- **Mages:** portals, food and water from a Mage near you.
- **Earn:** summon as a Warlock, sell portals as a Mage, or click for pay.
- **Trips:** what you earned and spent.
- **Call a Warlock:** in a group, find one nearby to summon who is missing.

A Warlock without a group can hire two clickers when a rider books. All gold is paid by hand in a trade.

Works with Wuber for summons and food. Portals, paid clickers and ratings need Hailstone on both sides; Find a Mage also reaches Mages without it. Don't run both addons.

## Coming from Wuber

Log in once with both on. Hailstone copies your trips and favourites, then offers to turn Wuber off. Lifetime counts are not copied: anyone can edit them.

`/hail` opens it.

## Sort order

The list is sorted by:

1. who can take you now
2. lowest price
3. random, redrawn each time you open the window

Favourites, your own trips and ratings are shown but never sorted by. Mages where you are standing come first.

The rule is `before` in `Hailstone/UI/Ride.lua` and `Hailstone/UI/Food.lua`. Riders are served in the order they booked. `tests/fairness` and `tests/window` fail if a name or a badge ever changes an order.

## Install

Copy the `Hailstone` folder to `World of Warcraft/_forever_/Interface/AddOns`.

## Development

Tests need Lua 5.1:

    sh tests/run.sh
    HAIL_UI=1 lua5.1 tests/run.lua --files=window
    lua5.1 tests/run.lua --files=stories

`tools/shots.sh` draws the window without the game. `tools/release.sh` makes the zip.

## Credit

Hailstone is a changed version of [Wuber](https://github.com/WuberAddon/wuber) 2.9.33 by Anita Lift, under the GPL 3.0. What changed is in [CHANGELOG.md](CHANGELOG.md). It is not made or endorsed by Wuber's author or by Blizzard.
