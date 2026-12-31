Book summons, portals, food and water from other players. A clean, lightweight and fair alternative to Wuber that works with it.

![The map with open Warlocks](https://raw.githubusercontent.com/L-josh/hailstone/main/docs/pictures/1-travel.jpg)

| Tab | What it's for |
| --- | --- |
| **Travel** | Pick a place on the map and get summoned there |
| **Mages** | Portals, food and water |
| **Earn** | Sell summons or portals, or click portals for pay |
| **Trips** | What you earned and spent |

## Fair, and anyone can check

Until version 3.0, Wuber put some drivers ahead of others because of who they were: its founder, and players it marked as VIG. It's [in their code](https://github.com/WuberAddon/wuber/blob/a1b3587b44090f3b7825f683deebe15678ef25da/Wuber/Core/Base.lua#L106), and [their page](https://www.curseforge.com/wow/addons/wuber) says it has ended. For us the trust is gone. A summon list has to be fair from the start, so we made one you don't have to take our word for.

- **Nobody gets a better place.** Not us, not our friends, nobody.
- **Set any price.** Wuber 3.0.1 hides Warlocks who charge less than 1g. Hailstone never hides anyone for their price.
- **The order** is who can take you now, then lowest price, then random. For Mages, who is near you comes first. Riders are served in the order they booked.
- **Ratings and your favourites** are shown, but never change the order.
- **Check it yourself:** all the code is public, and the order is set in [one place for Warlocks](https://github.com/L-josh/hailstone/blob/main/Hailstone/UI/Ride.lua) and [one for Mages](https://github.com/L-josh/hailstone/blob/main/Hailstone/UI/Food.lua).

## Travel

![Warlocks at one place, cheapest first](https://raw.githubusercontent.com/L-josh/hailstone/main/docs/pictures/2-warlocks.jpg)

- **Pick a place** on the map or search for it, then pick a Warlock. The price is on the button.
- **After you book**, the window shrinks to a small bar with your status. When the summon comes, press Accept on it. Closing the window never cancels.

![The small bar while you wait](https://raw.githubusercontent.com/L-josh/hailstone/main/docs/pictures/3-small-bar.jpg)

- **You pay when you arrive**, by trade. Then leave a thumb up or down.
- **No Warlock there?** Request a summon at your price. Warlocks in that zone get a pop-up, and you get one when somebody comes.
- **In a group?** Call a nearby Warlock to summon whoever is missing.

## Mages

![Mages nearby](https://raw.githubusercontent.com/L-josh/hailstone/main/docs/pictures/4-mages.jpg)

- **Portals:** pick a city, go to the Mage, pay, and click the portal.
- **Food and water:** order what you need. The Mage hands it over by trade.
- **Find a Mage** searches the players near you and whispers the ones you click, so it also reaches Mages without the addon.

## Earn

![A Warlock selling summons](https://raw.githubusercontent.com/L-josh/hailstone/main/docs/pictures/5-earn.jpg)

- **Warlocks:** set a price and press Start. Riders come to where you stand, and one button summons the next in line.
- **No clickers?** Hire two when a rider books. You set the pay.
- **Clickers:** sign up, and nearby Warlocks' offers pop up with the pay.
- **Mages:** pick your cities, set a price and press Start.

Close the window while you wait. Requests pop up.

## Works with Wuber

You can book summons and food with people who use Wuber, and they can book you. Portals, paid clickers and ratings need Hailstone on both sides.

Riders on Wuber only see you if you charge 1g or more.

Switching? Log in once with both on. Your trips and favourites are copied, and Hailstone offers to turn Wuber off. Don't keep both on.

## Good to know

- `/hail` opens it. There is a minimap button too.
- It stays in hidden chat channels while you play, so the Warlocks are there when you open it. Those count toward the game's channel limit.
- All gold is paid by hand in the normal trade window. Hailstone can't hold gold or promise that a player keeps their word.
- Some whispers are sent for you: your request when you book and a thank-you after you pay. If you sell summons, also replies to players asking for one in chat, and messages to your riders such as a reminder to pay. They all start with [Hailstone].
- By default you join the Warlock's group by yourself after booking, and leave it after paying. You accept the summon yourself, on the small bar or in the game's own box.
- Joining, leaving, thank-yous, chat replies and pay reminders can each be turned off behind the cog.
- In English, German, French, Spanish, Brazilian Portuguese, Russian, Korean, and Simplified and Traditional Chinese.

---

Based on [Wuber](https://github.com/WuberAddon/wuber) 2.9.33 by Anita Lift. Free software under the GPL 3.0, with the [source on GitHub](https://github.com/L-josh/hailstone). Not made or endorsed by Wuber's author or by Blizzard.
