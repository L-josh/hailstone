# Hailstone

Summons, portals and food for World of Warcraft: Forever. A clean, lightweight and fair alternative to Wuber that works with it.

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

## Fair, and anyone can check

Until version 3.0, Wuber put some drivers ahead of others because of who they were: its founder, and players it marked as VIG. It's [in their code](https://github.com/WuberAddon/wuber/blob/a1b3587b44090f3b7825f683deebe15678ef25da/Wuber/Core/Base.lua#L106), and [their page](https://www.curseforge.com/wow/addons/wuber) says it has ended. For us the trust is gone. A summon list has to be fair from the start, so we made one you don't have to take our word for.

- **Nobody gets a better place.** Not us, not our friends, nobody.
- **Set any price.** Wuber 3.0.1 hides Warlocks who charge less than 1g. Hailstone never hides anyone for their price.
- **The order** is who can take you now, then lowest price, then random. For Mages, who is near you comes first. Riders are served in the order they booked.
- **Ratings and your favourites** are shown, but never change the order.
- **Check it yourself:** all the code is public, and the order is set in [one place for Warlocks](Hailstone/UI/Ride.lua) and [one for Mages](Hailstone/UI/Food.lua).

The rule is `before` in both files. `tests/fairness` and `tests/window` fail if a name or a badge ever changes an order.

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
