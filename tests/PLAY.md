# Playing Hailstone without the game

    lua5.1 tests/play.lua my.txt          the last command's answer
    lua5.1 tests/play.lua my.txt --all    every command's answer

`my.txt` holds one command per line; `#` starts a comment. It is always played from the beginning, and always the same way. So: write a few lines, run, look, add lines, run again.

- `look Kaelin` shows what Kaelin sees, laid out as on the screen. `[12 Pay]` can be clicked: `click Kaelin 12` or `click Kaelin Pay`. A number stays with its button for the whole session, until a `reload`.
- `(grey)` cannot be used, `(x)` and `( )` are ticks, `*` is the open tab, `[68 number box "0" <coin-gold>]` is typed into.
- `<RedButton-Exit>` is a picture without words, named after its art. `hover` shows its tooltip, if it has one.
- `THE GAME'S OWN BOX` is not Hailstone's: invites, the summon box, the trade window.
- `!!` is a problem: a Lua error, something the game would block, a click that another window catches.
- `??` is a mistake in your line. It says what is possible, and the session goes on.
- First names are enough while they are unique.
- `[bot]` people have no Hailstone. They join when invited (not with `declines`), and do nothing else unless you say so.

## Commands

    world <preset>                       first line only
        empty     nobody, add people with person
        summon    Nyx (Warlock) at Everlook with two bots, Kaelin in Orgrimmar
        hire      Nyx (Warlock) alone at Ratchet, Bob and Ana there with Hailstone, Kaelin in Orgrimmar
        mage      Mira (Mage) and Kaelin in Orgrimmar
        mages     Kaelin and three Mages without Hailstone in Orgrimmar
        group     Kaelin's group at Blackrock Mountain, a Warlock bot next to it
    person <Name Surname> <class> <place> [money=50g] [level=60] [shards=10] [runes=5] [bot] [declines] [read]
        read      the first-visit cards are done
        declines  says no to invites
    group A, B, C                        the first leads

    look <who>                           without a name: everyone
    click / rightclick / hover <who> <number or words>
    type <who> <number, or gold | silver> <words>
    enter / tab / esc <who>
    pick <who> <line>                    of the open right-click menu
    scroll <who> up|down [notches]
    slash <who> /hail
    shot <who> <file.png>                a picture of Hailstone's windows

    wait <seconds> [<who> <words>]       with words: until they are on the screen
    move <who> <place>
    reload / logout / login <who>
    combat <who> on|off
    afk <who> on|off

    invite <who> <whom>
    accept / decline <who> [invite|summon|trade|raid]     the game's own box
    portal <who> [city]                  click the Warlock's portal, or walk through a Mage's
    cast <who> summon <name>             the spell from the game's own bars
    cast <who> portal <city>
    trade <who> <whom>
    gold <who> <sum>                     into the open trade
    put <who> <number> water|food|runes  into the open trade
    whisper <who> <whom> <words>
    say <who> [trade|party|general] <words>
    who <who> <question>                 the game's /who
    leavegroup <who>
    kick <who> <whom>

    shards <who> <number>
    runes <who> <number>
    bag <who> <number> water|food|runes
    help

`accept Kaelin summon` answers the game's box. Hailstone's own Accept is a button: `click Kaelin <number>`.

## A whole trip

A Warlock with two clickers in the group, and a rider, from booking to payment:

    # the Warlock signs up at Everlook for 1g
    world summon
    slash Nyx /hail
    click Nyx Okay
    click Nyx Earn
    click Nyx Okay
    type Nyx gold 1
    type Nyx silver 0
    enter Nyx
    click Nyx Start
    click Nyx RedButton-Exit
    wait 15
    # the rider books
    slash Kaelin /hail
    click Kaelin Okay
    wait 60 Kaelin 1 Warlock
    click Kaelin 1 Warlock
    click Kaelin 1g
    # booked: the invite is taken by itself
    wait 60 Nyx Summon Kaelin
    click Nyx Summon Kaelin
    wait 1
    portal Bob
    portal Cam
    accept Kaelin summon
    wait 3
    look Kaelin
    # the Warlock's addon opens the trade
    gold Kaelin 1g
    accept Kaelin trade
    accept Nyx trade
    wait 3
    click Kaelin ThumbUp
    click Kaelin Done
    click Kaelin Trips

The last line shows the trip in Kaelin's Trips, -1g.
