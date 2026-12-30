# Hailstone design

Title string: `Hailstone`. Slash command: `/hail`. Keep the title in one constant.

**Idea.** The flight master's window, for hire. The world map is the picture, a ride is a taxi line on it, and the list beside it is the fare board. The price is the button. One brand mark: a rune-marked stone, which moves along the line as the ride moves on.

Pictures: `mock.html`, `mock.png`. The mock's map, icons and font are stand-ins. The game's own art replaces them.

Checked against Blizzard's interface code, branch `forever`, build 1.60.1.71619. In the tables:

- **Code**: named in interface code that loads on Forever.
- **Data**: the live Forever tooltip data gives this name.
- **Guess**: not proven. Test in game.

Nothing here has been drawn in the game yet.

---

## 1. Window

| | |
|---|---|
| Template | `PortraitFrameTemplate` (Code) |
| Size | 872 x 516 |
| Anchor | `CENTER`, then the saved position. Drag by the title bar, `SetClampedToScreen(true)` |
| Strata | `HIGH`, toplevel. Name in `UISpecialFrames` so Escape closes it |
| Title | `frame:SetTitle("Hailstone")` |
| Portrait | `frame:SetPortraitToAsset(icon)`, icon = the stone (section 2) |
| Close | comes with the template (28 x 28 on Forever) |
| Help | `UIPanelInfoButton` (Code), 16 x 16, `TOPRIGHT -28, -3`, frame level 511 |
| Settings | Button 15 x 16, atlas `questlog-icon-setting` (Code), `TOPRIGHT -50, -3`, level 511. Highlight: same atlas, `ADD`, alpha 0.4 |

The title container sits at frame level 510, so Help and Settings must be above it.

**Two panels**, each `InsetFrameTemplate` (Code). Positions are from the window's `TOPLEFT`.

| Panel | x | y | w | h |
|---|---|---|---|---|
| Map | 8 | -26 | 564 | 482 |
| Side | 576 | -26 | 288 | 482 |
| Trips (replaces both) | 8 | -26 | 856 | 482 |

The portrait overlaps the map's corner, as on Blizzard's own flight map. Keep pins out of the top left 56 x 40.

**Tabs.** `PanelTabButtonTemplate` (Code), below the window: first `TOPLEFT` to window `BOTTOMLEFT 11, 2`, each next one 3 right of the last. Order: Ride, Food, Drive, Trips. Drive shows only for warlocks and for mages with a portal spell or conjured goods.

---

## 2. Assets

| Use | Name | Status |
|---|---|---|
| Window metal | nine-slice layout `PortraitFrameTemplate` | Code. Forever has its own offsets for this art |
| Window back | `Interface\FrameGeneral\UI-Background-Rock` | Code |
| Panel back | `Interface\FrameGeneral\UI-Background-Marble` | Code |
| Stone (portrait, minimap, marker) | `Interface\Icons\INV_Misc_Rune_06` | Data |
| Warlock ride | `Interface\Icons\Spell_Shadow_Twilight`, spell 698 | Data |
| Portal: Stormwind | `Spell_Arcane_PortalStormWind`, spell 10059 | Data |
| Portal: Ironforge | `Spell_Arcane_PortalIronForge`, spell 11416 | Data |
| Portal: Darnassus | `Spell_Arcane_PortalDarnassus`, spell 11419 | Data |
| Portal: Orgrimmar | `Spell_Arcane_PortalOrgrimmar`, spell 11417 | Data |
| Portal: Undercity, Thunder Bluff | spells 11418, 11420 | Guess |
| Water | `INV_Drink_18`, item 8079 | Data |
| Food | `INV_Misc_Food_73CinnamonRoll`, item 22895 | Data |
| Pin | atlas `Taxi_Frame_Gray` | Code |
| Pin, hovered or reached | atlas `Taxi_Frame_Yellow` | Code |
| You | atlas `Taxi_Frame_Green` | Code |
| Route line | atlas `_UI-Taxi-Line-horizontal` on a `Line` | Code |
| Row highlight | `Interface\QuestFrame\UI-QuestTitleHighlight`, `ADD` | Code |
| Divider | atlas `Options_HorizontalDivider` | Code |
| Coins | atlases `coin-gold`, `coin-silver` | Code |
| Tick, cross | atlases `common-icon-checkmark`, `common-icon-redx` | Code |
| Cast bar | atlases `ui-castingbar-background`, `ui-castingbar-filling-standard`, `ui-castingbar-frame` | Code |
| Parchment | atlas `QuestBG-Parchment` | Code |
| Round mask | `Interface\CharacterFrame\TempPortraitAlphaMask` | Code |
| Minimap ring | `Interface\Minimap\MiniMap-TrackingBorder` | Code |
| Minimap back | `Interface\Minimap\UI-Minimap-Background` | Code |
| Minimap highlight | `Interface\Minimap\UI-Minimap-ZoomButton-Highlight` | Code |

**Icons.** Ask the game first: `C_Spell.GetSpellTexture(id)`, `C_Item.GetItemIconByID(id)`. Use the path only if that returns nil.

**Atlases.** Run `C_Texture.GetAtlasInfo(name)` once at load. On nil, use: taxi pins `Interface\TaxiFrame\UI-Taxi-Icon-Green`, `-White` or `-Nub`; line `Interface\TaxiFrame\UI-Taxi-Line`.

**The stone.** A grey hexagonal slab with one gold rune, the icon of the Rune of Teleportation. The Hearthstone is `INV_Misc_Rune_01`, a white oval with a blue swirl. Never use that one. Crop the stone with `SetTexCoord(0.08, 0.92, 0.08, 0.92)` and the round mask.

---

## 3. Buttons and controls

| Use | Template | Size |
|---|---|---|
| Main action, one per screen | `SharedGoldRedButtonExtraLargeTemplate` | 260 x 36 |
| Main action beside Cancel | same | 166 x 36 |
| Price, Cancel, Close, Got it | `UIPanelButtonTemplate` (Code) | see screens |
| Search | `SearchBoxTemplate` (Code) | 260 x 20 |
| Place | `WowStyle1DropdownTemplate` (Code) | 260 x 25 |
| Price entry | `MoneyInputFrameTemplate` (Code), copper hidden | 128 x 20 |
| Stacks | `NumericInputSpinnerTemplate` (Code) | 31 x 20 plus arrows |
| Lists | `WowScrollBoxList` and `MinimalScrollBar` (Code) | bar 8 wide |
| Loading | `LoadingSpinnerTemplate` (Code) | 48 x 48 |
| Small floating frames | `TooltipBackdropTemplate` (Code) | |

The gold-edged template loads on Forever, but no Forever screen was found using its art (`128-GoldRedButton`), so the picture is a **Guess**. If the atlas check fails, use `SharedButtonLargeTemplate` (`128-RedButton`, widely used).

Icon frames: the icon cropped 0.08 to 0.92, on a black square 1 larger each side.

**The Summon and Portal button is a secure button.** Create it at login, parent `UIParent`, with `SecureActionButtonTemplate` plus the art template. Never parent or anchor it to the window: place it by coordinates over its slot, out of combat. Hide it in combat with `RegisterStateDriver(btn, "visibility", "[combat] hide; show")`. Mixing the two templates is a **Guess**.

---

## 4. Colour

| Use | Hex | r, g, b |
|---|---|---|
| Labels, places (`NORMAL_FONT_COLOR`) | FFD100 | 1, 0.82, 0 |
| Values, current step | FFFFFF | 1, 1, 1 |
| Quiet text | A39C90 | 0.64, 0.61, 0.56 |
| Off | 808080 | 0.5, 0.5, 0.5 |
| Here, earned, paid | 1AFF1A | 0.1, 1, 0.1 |
| Trouble | FF2020 | 1, 0.125, 0.125 |
| Route line, live | FFC81E | 1, 0.78, 0.12 |
| Route line, idle or on foot | B9B2A4 | 0.73, 0.70, 0.64 |
| Route line, not reached (side panel) | 6B6458 | 0.42, 0.39, 0.35 |
| Parchment text | 1C0F03 | 0.11, 0.06, 0.01 |
| Zebra row | white at 4% | |
| Dim behind Help | black at 60% | |

Names use `C_ClassColor.GetClassColor(class)`. No purple anywhere except the warlock class colour and the game's own spell icon.

## 5. Type

All Friz Quadrata, from the game's font objects (all Code).

| Use | Object | Size |
|---|---|---|
| Place in a row, step, label | `GameFontNormal` | 12 |
| Value | `GameFontHighlight` | 12 |
| Name in a row, small label | `GameFontHighlightSmall`, `GameFontNormalSmall` | 10 |
| Ride title, current step | `GameFontNormalLarge`, `GameFontHighlightLarge` | 16 |
| Declined and similar | `GameFontNormalHuge` | 20 |
| Quiet, off | `GameFontDisable`, recoloured to quiet | 12 |
| Trouble | `GameFontRed` | 12 |
| Help title | `QuestTitleFont` | game's |
| Help lines | `QuestFont` | game's |

Side padding 14. Never size a frame from measured text while building: give labels a fixed width and `SetWordWrap(false)`.

Money: `GetMoneyString(copper)`. Leave out zero parts.

---

## 6. The map

One picture, both continents, no tabs and no zoom.

- Map ID: 947 (Azeroth). It is **not** in the interface code; another Forever addon uses it. If it has no art, use `C_Map.GetFallbackWorldMapID()`.
- Art: `C_Map.GetMapArtLayers(id)` and `C_Map.GetMapArtLayerTextures(id, 1)`, tiled into a child frame.
- Fit: scale the art to 482 high, centre it, clip with `SetClipsChildren(true)`. For 1002 x 668 art that is a scale of 0.722, 723 wide, 79 cut each side.
- Place a zone point: `C_Map.GetWorldPosFromMapPos(zone, pos)`, then `C_Map.GetMapPosFromWorldPos(continent, world, 947)`.
- Your own position can be nil in an instance. Then draw no green pin and no line.

| Thing | Size |
|---|---|
| Pin | 16 |
| Pin, hovered | 20 |
| You | 22 |
| Mage on a portal route | spell icon 26 |
| Stone | 26 |
| Rider on Drive | 13, white disc in class colour |
| Line thickness | 24 to start. The atlas has soft edges, so tune in game until the visible line is about 3 |

**Warlock:** one straight line, you to the place.
**Mage:** two lines. Idle colour from you to the mage, live colour from the mage to the place, the portal icon at the bend. If you are already in the mage's zone, only the second line.

Only places with an open driver get a pin. Hovering a row lights its pin and line. Hovering a pin lights its rows. Clicking a pin puts the place in the search box. Clicking it again clears it.

---

## 7. Screens

Positions are from the side panel's `TOPLEFT` unless said.

### Ride

| Part | Position | Size |
|---|---|---|
| Search | 14, -10 | 260 x 20 |
| List | 8, -40 | 260 x 430 |
| Scroll bar | right -7, -42 | 8 x 430. Hidden when not needed |

Row, 260 x 42, pitch 43:

| Part | Position | Font |
|---|---|---|
| Spell icon, 28 | 4, -7 | |
| Place | 40, -8, width 140 | `GameFontNormal`, white when hovered |
| Name, class colour | 40, -23, width 140 | `GameFontHighlightSmall` |
| Mage's own place | after the name | quiet, or green if you are there |
| Price button, 72 x 22 | `RIGHT -4` | the price |

- Clicking a price books. There is no second step and no selection.
- One list for warlocks and mages. Spell icon and class colour tell them apart. A mage gets one row for each city.
- **Order: cheapest first. Equal prices are shuffled each time the window opens. No other rule, no exceptions, no list of names in the code.**
- Your own offer is not listed.

### Ride in progress

The list is replaced by the ride. The map keeps only this ride's pins, line and stone.

| Part | Position | Size, font |
|---|---|---|
| Spell icon | 14, -14 | 40 |
| Place | 66, -15 | `GameFontNormalLarge` |
| Name | 66, -37 | `GameFontHighlight`, class colour. Click opens a whisper |
| Price | right -14, -17 | `GameFontHighlight` |
| Divider | 12, -66 | 264 wide |
| Steps | first at 28, -100, last at 28, -376 | evenly spaced |
| Step label | 54, level with its pin | |
| Detail | 54, 13 under the step | 206 wide |
| Cancel | 14, bottom 17 | 78 x 30 |
| Main action | right -14, bottom 14 | 166 x 36, or 260 x 36 with no Cancel |

Steps are pins (16) joined by the taxi line. Reached: yellow pin, live line, gold label. Current: the stone (30) with a soft glow, white 16 label. To come: grey pin, quiet label.

| Ride | Steps |
|---|---|
| Warlock | Booked, In group, Portal, *place* |
| Mage | Booked, In group, *mage's place*, Portal, *city* |
| Food | Booked, On the way, Delivered |

| Current step | Detail | Main action |
|---|---|---|
| Booked | time waited, `0:12` | none |
| Invite waiting | time waited | Cancel |
| In group | 2nd in line | none |
| Mage's place | 2:40 away | Map pin |
| Portal, casting | cast bar 206 x 14 | none |
| Portal, summon waiting | time left, `1:48` | Accept (never Cancel while the summon is up; the bar moves out from under the game's box) |
| Arrived | none | Pay |

The stone sits on the map line at: Booked 0, In group 0.33, Portal 0.66, arrived 1. For a mage it sits at the bend until the portal opens.

### Pay and done

- **Pay** with the price on it, 260 x 36. It opens the trade. Addons may not put gold in a trade on Forever, so the rider types it.
- Off with the detail `Too far to trade` until the driver is in range.
- After the trade: green tick (`common-icon-checkmark`, 16) in place of the price, detail `Paid` in green, main action **Done**. Goes back to the list by itself after 10 seconds.
- If less was paid, Pay stays and shows what is left.

### Drive, closed

Warlock:

| Part | Position | Size |
|---|---|---|
| Summon to | 14, -16 | small label |
| Place | 14, -32 | 260 x 25 |
| Price | 14, -74 | small label |
| Price entry | 14, -90 | |
| Divider | -128 | |
| Crew | 14, -142 | small label |
| Slot 1, slot 2 | 20, -162 and 156, -162 | 40 round |
| Open | 14, bottom 14 | 260 x 36 |

Mage:

| Part | Position | Size |
|---|---|---|
| Portals | 14, -16 | small label |
| City icons | 16, -34, pitch 48 | 36 each |
| Price, entry | 14, -86 and -102 | |
| Divider | -140 | |
| Food and water | 14, -154 | small label |
| Water, food | 16, -172, pitch 48 | 36 each |
| Per stack, entry | 14, -224 and -240 | |
| Open | 14, bottom 14 | 260 x 36 |

Icons are switches. On: full colour, 2 gold edge. Off: `SetDesaturated(true)`, brightness 0.5. Show only cities the mage knows. Open is off until something is on and priced.

Map: your green pin where you summon to.

### Drive, open

| Part | Position | Size |
|---|---|---|
| Icon | 14, -14 | 28 |
| Place, or cities | 52, -14, width 150 | `GameFontNormal` |
| Price | 52, -30 | small, white |
| Close | right -14, -17 | 62 x 22 |
| Divider | -54 | |
| Queue | 8, -62 | 260 x 260. Mage: 260 x 350 |
| Divider | -330 | warlock only |
| Crew | -342 | warlock only |
| Main action | 14, bottom 14 | 260 x 36 |

Queue row, 260 x 36, pitch 37: name at 8, -5 in class colour; where they are, or the order, at 8, -20 small and quiet; state at right -6.

| State | Shown as |
|---|---|
| Asking | tick and cross, 22 each |
| Invited | Invited, quiet |
| In group | In group |
| Next | Next, white, row lit |
| Coming to the mage | On the way |
| At the mage | Here |
| Done, unpaid | the price owed |
| Paid | removed after 5 seconds |

First booked, first served. Main action for the lit row:

| When | Label |
|---|---|
| Warlock, rider ready | Summon Kaelin |
| Crew short | Need 1 more (off) |
| Nobody ready | Summon (off) |
| Mage, rider here | Portal: Ironforge |
| Portal on its 1 minute cooldown | Portal 0:42 (off) |
| Food order, too few in bags | Conjure water, Conjure food |
| Food order, buyer near | Trade Hilda |

Map: a line from each rider to you, live for the next one, idle for the rest. The stone travels on the live one.

### Crew

Not a screen. Two slots, because Ritual of Summoning needs the warlock and two more (Data). Filled: `SetPortraitTexture` in a round mask with a gold ring, name and cut beside it. Empty: a plus. Clicking an empty slot lists the party. Clicking a filled one opens `MenuUtil.CreateContextMenu`: the name, Cut (None, 5%, 10%, 15%, 20%), Remove. Crew never join the queue.

### Food

| Part | Position | Size |
|---|---|---|
| Water icon, stacks | 14, -12 and 75, -17 | 30, spinner |
| Food icon, stacks | 150, -12 and 211, -17 | 30, spinner |
| Divider | -52 | |
| List | 8, -56 | 260 x 414 |

0 to 6 stacks between them, one trade. Same rows as Ride without the icon, text at 10. The place is where the mage is, green if you are there too. The price is for the whole order. Mages who cannot fill it are left out. Price buttons are off at 0 stacks.

### Trips

| Column | x | w |
|---|---|---|
| Date | 54 | 92 |
| Trip | 146 | 310 |
| With | 456 | 240 |
| Gold | 696 | 144, right |

Header 22 high at -2, background `UI-Background-Rock`. Rows 28, zebra, from -26. Icon 20. Newest first. Earned is green with a plus, spent is white with a minus. Footer 32: `Earned` and `Spent` totals at 63 and 223. Keep the last 500.

### Settings

No screen of our own. The cog opens the game's Options: `Settings.RegisterVerticalLayoutCategory("Hailstone")`, `Settings.RegisterAddOnCategory`, `Settings.CreateCheckbox`, `Settings.OpenToCategory` (all Code). Six ticks, all on, no tooltips. In combat the cog is off.

### Help and first open

One parchment card over the dimmed window. Opens by itself the first time each of Ride and Drive is opened, then only from the i button. Blizzard's own help overlay is switched off on Forever, so do not build on `MainHelpPlateButton`.

| Part | Position in the card | Size |
|---|---|---|
| Card | window `TOPLEFT` 211, -92 | 450 x 326 |
| Title | top -22 | centred |
| Pictures | 49, from -66, pitch 43 | 30 |
| Lines | 112, 7 below the picture's top | 318 wide |
| Got it | bottom 16 | 120 x 26 |

The card fill is `QuestBG-Parchment` stretched to fit. How it looks wider than tall is a **Guess**; if poor, use a flat D9BD8C.

### Compact strip

Shown while a ride or shift is on and the window is shut. `TooltipBackdropTemplate`, 348 x 46, first at `TOP 0, -120`, draggable, position saved. Clicking it opens the window.

| Part | Position | Size |
|---|---|---|
| Steps | 20 to 116, centred | pins 10, stone 20, line half as thick |
| Place | 136, -8 | `GameFontNormal` |
| State | 136, -24 | `GameFontHighlightSmall` |
| Action | right -12, centred | 84 x 22 |

Driver: spell icon 28 at 12, text at 52, Summon button 120 x 22 (the same secure button, moved here out of combat). Crew: spell icon, `Click the portal`, their cut.

### Minimap button

31 x 31 on the minimap's edge. Back 20 x 20, stone 20 x 20 in the round mask, ring 53 x 53 at `TOPLEFT`, the zoom highlight. Drag to move, click to open. Also list it in the game's addon menu with `AddonCompartmentFunc`.

---

## 8. States

| State | What shows |
|---|---|
| Loading | spinner at the centre of the list, 3 seconds at most |
| Nobody online | `No drivers online` at the centre, quiet |
| Nobody going there | `No drivers to Everlook`, and **Tell me** (120 x 26). Pressed: `Watching`, off |
| No mage | `No mages online` |
| In combat | `In combat` in red over the search box, all prices off. The list stays |
| Declined | `Declined` 20 high at the centre, main action **Other drivers** |
| No answer in 45 seconds | `No answer`, same action |
| Driver offline | `Went offline`, same action |
| Driver closed | `Closed`, same action |
| Not enough gold | price button off, price in red |
| Your group is full | `Group is full` in red over the search box |
| No riders | `No riders yet` at the centre of the queue |
| Driver away or in a dungeon | `Paused` in place of the price, quiet |
| Empty trips | `No trips yet` |

**Other drivers** goes back to the list with the same place still picked.

---

## 9. Every string

**Tabs:** Ride, Food, Drive, Trips

**Ride:** Where to? / No drivers online / No drivers to %s / Tell me / Watching / In combat / Group is full

**Steps:** Booked / In group / Portal / On the way / Delivered

**Details:** %s in line (1st, 2nd, 3rd) / %s away / Paid / Too far to trade

**Actions:** Cancel / Map pin / Accept / Pay %s / Done / Other drivers

**Endings:** Declined / No answer / Went offline / Closed

**Drive:** Summon to / Where I stand / Price / Crew / Portals / Food and water / Per stack / Open / Close / No riders yet / Next / Invited / Here / Paused / Need %d more / Summon / Summon %s / Portal: %s / Portal %s / Conjure water / Conjure food / Trade %s / %d water, %d food

**Crew:** Cut / None / Remove / %s wants you as crew. / Your cut: %d%% / Accept / Decline / Click the portal / Crew, %d%%

**Food:** No mages online

**Trips:** Date / Trip / With / Gold / Earned / Spent / No trips yet

**Strip:** %d riders / 1 rider / Arrived

**Tooltips:** place name, `%d drivers` or `1 driver` / driver name, `%d waiting` / mage name, `In %s` / minimap: Hailstone, `%d drivers online`. Water and food icons use the game's item tooltip.

**Settings:** Accept riders automatically / Join my driver's group / Pause when away / Ride strip / Sounds / Minimap button

**Chat, only after Tell me:** %s is going to %s for %s.

**Help, Riding:**

1. (warlock icon) A warlock summons you.
2. (portal icon) A mage opens a portal. Go to the mage.
3. (price button) Press a price to book.
4. (coin) Pay by trade when you arrive.
5. (stone) Cheapest first, ties shuffled. No favourites.

**Help, Driving:** warlocks see 1, 2 and 4; mages see 3 and 4.

1. (warlock icon) You need two crew to click the portal.
2. (plus) Press a crew slot to add someone.
3. (portal icon) Pick your cities and set a price.
4. (red button) The big button does the next job.

Button: Got it

No interpuncts, no full stops on labels, no tooltips that repeat a label.

---

## 10. Motion

- Stone moves between steps: `Translation`, 0.6 seconds, smooth out.
- Stone's glow while your click is needed: alpha 0.4 to 0.9, 0.8 seconds, bounce. Otherwise still.
- Line on hover: Blizzard's own reveal, 0.15 seconds.
- Nothing else moves. Never scale a frame that holds text.

## 11. Sound

All in `SOUNDKIT` on Forever (Code). One tick turns them all off.

| When | Name | ID |
|---|---|---|
| Window opens, closes | `IG_MAINMENU_OPEN`, `IG_MAINMENU_CLOSE` | 850, 851 |
| Tab | `IG_CHARACTER_INFO_TAB` | 841 |
| Book, Open, Close | `IG_MAINMENU_OPTION_CHECKBOX_ON` | 856 |
| Driver accepted | `IG_PLAYER_INVITE` | 880 |
| Your click is needed | `READY_CHECK` | 8960 |
| New rider | `TELL_MESSAGE` | 3081 |
| Paid | `LOOT_WINDOW_COIN_SOUND` | 120 |
| Declined, offline, no answer | `LFG_DENIED` | 17341 |

---

## 12. Check in game first

1. `C_Texture.GetAtlasInfo` for every atlas above, most of all `128-GoldRedButton`.
2. Map 947: has art, its size, and that places land where they should.
3. Taxi line thickness.
4. The secure button with the gold-edged art.
5. Names are first name and surname. The longest must fit 140 beside a mage's place, or cut the name, not the place.
6. Parchment stretched sideways.
7. Window at small game sizes: 872 x 548 with tabs must fit. If not, `SetScale` down to fit.
