# Stories

Each story is played from start to end by made-up players in a small copy of the game. They only look at the screen, click, type, trade, walk, reload and log out. What each one sees is checked at every step, and so is the gold.

Run: `lua5.1 tests/run.lua --files=stories`

309 stories, all passing on 2026-12-31.

Beside them, AI players use the addon like people who have never seen it: [PLAY.md](../tests/PLAY.md). What they find becomes a story.

## Rider

[rider_test](../tests/stories/rider_test.lua)

- A rider books, is summoned, pays, votes and finds it in Trips
- A rider's thumb up is seen by the next rider, and by the Warlock in Trips
- A rider is told no by a Warlock and is back at the list
- A rider is told no by a Warlock who answers each rider by hand, clickers in the group
- A rider gets no answer from a Warlock who is not looking
- A rider's Warlock is offline by the time of the click
- A rider's Warlock goes offline before the invite
- A rider's Warlock goes offline after the rider joined: Cancel leaves at once
- A rider's Warlock goes offline after the rider joined: whoever waits is told in the end
- A rider cancels before joining
- A Warlock's invite does not arrive: the rider sees that; the next one comes
- A whole trip on the small bar: booked, summoned, paid, and the big window never comes back
- Closing the window cancels nothing; Cancel on the bar does, and the place page is still there
- Another button comes under the finger that was going for Cancel: that click is neither
- The game's box opens: the bar is above it from the start and stays where it is
- The bar was dragged to where the game's box opens: it makes way, and goes home after
- A summon from somebody else while I wait: the bar shows no Cancel under the game's box
- The game's summon box is lost: the bar still has its Accept
- No from the Warlock: Back on the bar leads to the others who go there
- A rider who joins by hand, then cancels in the group
- A rider without the gold cannot book
- A rider in a group must leave it first
- A rider clicks just as the price goes up: nothing is booked at the new price unseen
- A rider's summon arrives in a fight and waits until it is over
- A rider overlooks the summon, it runs out, and the second one works
- A rider reloads in the group and again before paying, and loses nothing
- A rider opens Trips while the card still asks for a thumb
- A rider asks for a summon where no Warlock is, one starts, and the card leads to a paid trip
- A rider takes the request back
- A rider's request runs out after half an hour and can be asked again
- A rider's request is answered by two Warlocks; the rider takes the second
- Typed fast and Enter at once: the place typed opens, not the one that was on top before
- A rider opens the window while Warlocks are still coming in, then again later

[money_test](../tests/stories/money_test.lua)

- The fare given to a hired clicker is not the fare
- A part of the fare given to a hired clicker takes nothing off
- A rider who leaves without paying: Not paid, also in Trips, until the gold comes after all
- The gold comes after Done: Trips still count it
- A fare half paid says how much of it
- A rider who paid ahead and is put out of the group finds it in Trips
- A rider who paid ahead and cancels finds it in Trips
- A rider put out of the group is told so, and who leaves too
- The Warlock leaves the group: the rider reads that
- Only words about a summon, a price or a place make a card
- Booking and cancelling the same Warlock again and again takes longer each time
- Who did not pay last time asks first, and is told of by that, until they pay
- A rider for whom the group has no room reads Group full
- A raid that takes a moment to form is no refusal
- A client that asks for the raid with another box refuses nobody
- The game's summon box is refused: said, and there is a way out
- A Warlock who answers by hand and does not: Asked, then No answer
- A Warlock who answers by hand says yes after a while
- In the group and not summoned: how long, and Cancel stays
- A price too low is put right first, and sent by the next press
- A double click on Request summon is one click
- Not now, or a card nobody looked at, keeps the request; the same Warlock is not offered again soon
- No Warlock, but a Mage beside me sells the way there
- After Done the page of the place where I stand is gone
- In a group and booking alone: Leave group is right there
- A rider put out of the group with the summon on the screen owes nothing
- Cancel with the summon on the screen takes the game's box along
- A summon taken after Cancel all the same is a ride with its fare
- A declined summon: the Warlock knows at once, Ask again brings the next, the third no is the last
- Gold before the summon ends the wait after a no, and three noes take no paid rider off the list
- Two noes: the others go first
- A missed summon waits for Ask again
- A reload that loses the summon box: Accept is on the bar, and nobody is told of a cancel
- After a trip the list of places is there at once
- A Warlock who is away says so, and the others are one click away
- A Warlock who does nothing for two minutes: No answer
- The place where I stand, typed: You're here
- A zone, typed: it is in the list with its towns, whether I stand in it or not
- /hail opens on what is running
- A price that has just gone up is not booked by a click meant for the old one
- The Warlock hears who has the fare, and the rider still owes it
- Too much or too little in the trade is said before it is given
- Gold the rider has accepted is on the big button though another rider waits
- Thanks and no are no request; a whisper without a price is a card, not an invite
- Who was told the price and whispers again is invited
- A request in the list: what they want, and the price beside the tick
- A thumb is a thumb for the Warlock
- In combat nobody is put out of the group, and it is said

[any_price_test](../tests/stories/any_price_test.lua)

- A new seller starts at 1g: summons, portals, and the offer to a Mage without it
- A Warlock who asks 3 silver is on the list, first, and is paid 3 silver
- An empty price is 1 silver, the least the two boxes show

[chat_offers_test](../tests/stories/chat_offers_test.lua)

- An offer in Trade in Orgrimmar is in Travel in Winterspring, and the whisper goes to the seller
- An offer stands among the others by its price
- Two hear it, one tells it
- An offer runs out five minutes after it was said
- Show offers from chat off: nothing is told and nothing shown
- The other faction hears nothing
- One who makes up ten sellers gets four
- A made-up price gives way when two players say another
- The seller opens Hailstone and is a Warlock like the others
- My own ears win, and the seller's new price counts
- A seller who says no is gone
- Quiet in a fight, and nothing old after it
- A busy Trade: at most one message in 15 seconds, and room for a request
- Offers as people really type them

[languages_test](../tests/stories/languages_test.lua)

- A rider finds Everlook by its own name, in seven languages:
- Where I stand is read by the town's own name

## Warlock

[warlock_test](../tests/stories/warlock_test.lua)

- A Warlock takes three riders in the order they booked, clickers from the own group
- A Warlock who answers each rider by hand says yes by the pop-up, clickers from the own group
- A Warlock hires two clickers for 1g each, summons for 5g and pays them, by pop-ups and the small bar
- A Warlock hires and nobody comes to click, then asks again from the bar and two come
- A Warlock changes the zone while hiring: the rider is told where the summon goes now
- A Warlock changes the zone while hiring: nobody is offered work at the old place any more
- A Warlock changes the zone with the rider in the group: the rider is told why
- A Warlock's clicker leaves halfway, another one is hired and the rider still gets there
- A Warlock is told on the small bar that a clicker left
- A Warlock stops with a rider waiting: asked first, No keeps going
- A Warlock stops with a rider waiting: the rider is told and both are free
- A Warlock's rider never pays: reminded, then marked as not paid; off the list once they leave
- A Warlock removes a rider by hand: gone from the list and from the group
- A Warlock's rider leaves the group
- A Warlock runs out of shards: nobody new can book until there are some
- A Warlock runs out of shards with a rider in the group: no cast until there are some

[gather_test](../tests/stories/gather_test.lua)

- Gather: a friend arrives, walks off, comes back
- Gather: a friend goes offline and comes back
- Gather: friends who join while the page is open, and while the window is shut
- Gather: taken off by hand, a friend stays out until added again
- Gather: taken off by hand, a friend stays out after a /reload
- Gather: a friend who leaves the group is no clicker, and one again when back
- Gather: a raid of ten fills the four places and no more
- Gather: Start with six friends beside me: the two who are no clickers are not billed as riders
- Gather: Start with a friend beside me whom I took off: not billed as a rider
- Gather: friends far away who wait for a summon are no clickers
- Gather: nobody hears a word before Start
- Gather: somebody with Hailstone taken off by hand is not asked behind my back
- Gather: somebody with Hailstone who presses Leave is not counted any more
- Gather: one taken by hand who presses Leave stays out, also after a minute
- Gather: a rider who paid and stays in the group is no clicker after Stop
- Gather: a rider who paid is no clicker after Stop and a /reload
- Gather: a group somebody else leads: beside me they click, and Start works
- Gather: Hire and back to My group
- Gather: gathered, then Hire: a friend who left the group books and pays like anybody
- Gather: gathered, then Hire: with those friends gone, clickers for hire are called
- Gather: gathered, then Hire with the friends still beside me: they click, nobody is hired
- Gather: gathered, then a clicker for others: Sign up works
- Gather: Start with one, Stop, and the group is gathered anew

[warlock_fixes_test](../tests/stories/warlock_fixes_test.lua)

- A Warlock types a price and presses Start without Enter: riders see that price
- A Warlock's clicker walks off but stays in the group: no rider can book, both are told
- A Warlock always summons to where they stand, also with a place left over from before
- A rider who books is heard by the Warlock with the window shut
- Searching a zone's name lists its places
- A zone typed with a space, in short, or with a slip brings its town and the Warlock there
- Every zone's name brings every place in it that is for my side
- A Warlock alone at first login: Start says what is missing
- A refusal in a fight says nothing about the next try after it
- A new Warlock who picks Hire gets a price that leaves something
- Somebody far down the road is not a clicker
- Un'Goro finds its town

## Clicker and group

[on_test](../tests/stories/on_test.lua)

- A clicker signs up: a note, nothing until a Warlock calls, then the pop-up, and the bar only to click
- A note about being signed up goes with a click, and with Stop
- A clicker with pop-ups off keeps the window: an offer would come unseen
- A Warlock starts: a note, nothing while nobody books, the bar when a rider does, gone when they are paid and away
- A Warlock's clicker walks off while nobody books: the bar comes to say so, and goes when they are back
- A Mage starts: a note, nothing until somebody asks for a portal

[clicker_test](../tests/stories/clicker_test.lua)

- A clicker signs up, gets the offer, joins, clicks and is paid
- A clicker says no and stays signed up
- A clicker who takes every offer joins without a click
- A clicker who wants 2g gets no offer for 1g
- A clicker in another zone gets no offer
- A clicker reloads and leaves, and keeps what is owed until it is paid
- A clicker still sees the Warlock open after a /reload
- A clicker leaves before the first summon: nothing is owed
- A clicker leaves before the first summon: the Warlock's count goes back down
- A clicker who left stands beside the Warlock: Pay opens the trade or says how

[group_test](../tests/stories/group_test.lua)

- A group finds a Warlock by /who, whispers, invites, everyone is summoned and the Warlock is paid
- A group's call reaches a Warlock with Hailstone, who takes it by the card and summons two
- A group's call is turned down by the Warlock and goes on
- A full group of five calls a Warlock: a raid for the summon, a party again after it
- A group whose Warlock was paid and left calls nobody else
- A group without a second player at the place is told so

[group_fixes_test](../tests/stories/group_fixes_test.lua)

- 1 a search finds the Warlock whom /who lists under the big zone
- 1 the next zone is on the button while the game makes one wait
- 2 the Warlock of a call has a screen and a bar with Summon
- 2 a summon cast by hand leaves no rider at another price
- 3 a full group is told that the invite makes a raid
- 4 the second Warlock is told that the first has the job
- 4 a Warlock who still has the card up cannot take a job that is taken
- 5 a cancelled call can't be accepted, and the Warlock in the group is told
- 6 nobody comes: the call ends, and can be made again
- 6 everybody says no: a minute later the call is over
- 6 a whispered yes brings a card while the window is shut
- 7 the leader sees Call a Warlock, not that they must leave
- 7 a member who cannot invite is not offered a call
- 8 a whispered no reads Said no, and a later yes counts
- 8 what is a no
- 9 one who is offline is named, not waited for and not billed
- 9 who came before the Warlock, or was kicked, is not billed
- 10 the leader is told to click the portal
- 10 the same while the game hides what others cast
- 11 gold handed back counts
- 12 after a no the same caller stays quiet
- 13 a double click on Leave keeps the debt, and Paid asks first and is in Trips
- 14 a Warlock who never pays is asked, and the clicker signs up again
- 15 a missed offer comes again
- 16 a job taken by itself, the portal and the money are heard
- 16 a Warlock's yes is heard
- 17 another group ends the sign-up, and says so
- 17 a clicker who walks off is told, and so is the Warlock
- 18 Click the portal is a line that comes with the portal and goes with the click
- 19 Start takes the clickers who already stand here
- 19 with nobody booked there is no bar; Hire early is in the window
- R1 a Warlock open for riders who takes a call: the group is paid for once, and riders wait
- R1 a Warlock who has a rider gets no call
- R3 Cancel after a summon asks, and the debt stays on both sides
- R3 before anybody was summoned Cancel just cancels
- R4 a /reload keeps the call, the job and what is owed
- R5 after a yes the Warlock reads that they wait, and is told when no invite comes
- R6 a price whispered back is on the row, and is the price
- R7 one who walked in is not billed
- R10 the steps of a call
- R13 the form has the arrow back, no red button
- R22 a /who the game does not answer is tried again, the same zone
- R23 the search in another language
- R14 a clicker who asks to be paid is no rider: the Warlock gets Pay
- R15 gold handed back to the payer counts
- R16 the bar says whom to pay
- R17 Hire pressed again asks those who missed it at once
- R17 nobody answers: told within about two minutes
- R18 a friend with Hailstone in the group is a clicker without a question
- R19 a Warlock who logs off is Offline, and the bar says what they owe

## Mage

[mage_test](../tests/stories/mage_test.lua)

- A Mage sells a portal to two riders for two cities
- A Mage's rider in another zone is told where to go, and pays there
- A Mage's rider does not pay: no portal, and Remove lets both go
- A Mage without a Rune of Portals sees why, buys one and casts
- A Mage is paid by two riders right after each other, and both count
- A Mage whose portal is on cooldown sees how long, then casts
- A Mage says no
- A Mage says yes by the pop-up
- A Mage conjures an order of food and water, hands it over and is paid
- A Mage turns an order down by the pop-up

[find_mage_test](../tests/stories/find_mage_test.lua)

- Find a Mage: searched, whispered, answered, invited, paid, through the portal and in Trips
- Find a Mage: nobody replies, and half an hour later the same Mage can be asked again
- Find a Mage: a Mage who whispers without being asked is not taken for a yes
- Find a Mage: only Mages who can have the portal
- Find a Mage: a search that gives nobody says so and goes on to the capital
- Find a Mage: the game never answers a search
- Find a Mage: searched twice, everybody is there once and as they are now
- Find a Mage: one who logged off is gone after the next search
- Find a Mage: whispered, then /reload; found again they are not whispered twice
- Find a Mage: whispered, /reload, the yes comes before the next search: the Mage can still be invited
- Find a Mage: in a group somebody else leads
- Find a Mage: my own group and I lead: the Mage joins it
- Find a Mage: two Mages reply, both come first, and the second can still be invited
- Find a Mage: another city and price after asking: the next Mage is asked for those, and the first trade is written as agreed
- Find a Mage: nothing below the least price can be offered, and the price stays after a /reload
- Find a Mage: from a capital that is not the first one
- Find a Mage: from the Horde's first capital only one zone is asked
- Find a Mage: on the Alliance side
- Find a Mage: in a fight nothing is searched, whispered or lost
- Find a Mage: one who has Hailstone too is whispered, invited and paid like any other
- Find a Mage: whispered, then booked from the list instead: paid once, one line in Trips
- Find a Mage: a second portal from the same Mage an hour later starts over
- Find a Mage: the search for a Warlock and this one do not mix
- Find a Mage: the game's late answer to the Warlock search does not end this one
- Find a Mage: a full capital does not hide the Mages of the next zone
- Find a Mage: many low Mages do not crowd out the ones who can go to Thunder Bluff
- Find a Mage: on a German client the capital is searched by its German name

[mage_fixes_test](../tests/stories/mage_fixes_test.lua)

- 1: a Mage who reloads keeps the paid rider, and casts
- 1: a Mage who reloads is still open for the next rider
- 1: the rider's own /reload keeps the paid portal
- 1: a food order lives through a /reload of both
- 2, 18: a rider who missed the paid portal is told, asks again and gets another
- 3: Stop with a paid rider asks first, and the rider is told and stays
- 4: without a Rune of Portals nothing is offered
- 5: an order from another city waits for the Mage's yes and says where it is
- 6: conjuring counts what is there
- 7: food for a copper is not sold
- 7: gold without the food is not delivered, and not asked for twice
- 8: gold handed back is not paid
- 9: a Mage who takes the gold and kicks: what was paid stays written down
- 10: part of the price: what is still owed, and it stays in Trips
- 10: a rider elsewhere is said to be there
- 11: who pays while that portal stands takes it, without a second rune
- 12: portals and food both on: both are named, with their price
- 13, 20: water alone is not the order
- 14: the last runes are told, combat says so, and no second click while casting
- 16: an away Mage is not offered
- 19: a Mage who never casts: how long, and an end by the rider
- 19: a Mage who logs off is said to be offline
- 17, 21, 22: a no is a no; another price is another question; pay, portal, out of the group
- R2 1: removed in the middle of the trade, then paid: both write it down, the gold is owed, nobody is sent away
- R2 1: food taken off the list in the middle of the trade, then handed over and paid
- R2 2, 3: Remove asks first; what is owed stays until it is given back, then Trips and the vote are clean
- R2 3: Stop with a paid order: the Mage still sees whom they owe, also after a /reload
- R2 4: a copper buys no vote
- R2 5: a rune is not food
- R2 6, 7, 22: the trade says what is missing, in the window and in the bar
- R2 7: too much for a portal, before and after
- R2 6: food for nothing is not paid
- R2 8: in somebody else's group nothing is sold
- R2 9: who does not pay loses the place after five minutes
- R2 10: book and cancel, again and again: the wait grows
- R2 11: who has not paid is named before the cast, and written down when they go through
- R2 11: a paid rider who logged off gets no portal and is Offline; one who leaves is told of
- R2 11: the last rune is gone: the paid rider is told, and when it goes on
- R2 12: a click just after the price of food went up does not order
- R2 13: a Mage without the addon names a price, or asks
- R2 14, 18, 19: asked, then booked; no riders; busy
- R2 15, 16: out of runes with food on, and food next, say Food and water
- R2 16: nothing to press: one line, no button
- R2 24: Theramore and Stonard are not sold; an unknown letter is nothing
- R2 26: the game hides which spell the Mage casts: the long one of a paid Mage is the portal

## With and without Wuber's channels, each played three ways

[own_channel_test](../tests/stories/own_channel_test.lua)

- A rider finds a Warlock, is summoned and pays
- The rider cancels and the Warlock's list is empty again
- A rider where no Warlock is asks, a Warlock there gets the pop-up
- A Mage's portal is seen by a buyer
