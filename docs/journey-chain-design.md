# Quest chain diagram: design brief

For PR [#8734](https://github.com/Questie/Questie/pull/8734). Agreed in a design review on 2026-12-30. The parts under
[Still open](#still-open) are not decided.

The PR gets the hard part right: the quest graph, with its choices, groups and breadcrumbs. This brief is about how the
diagram looks and reads. All pictures are from a prototype running in the Forever client with real quest data.

![Quest cards in the Welcome to the Jungle chain](journey-chain/cards.png)

## What it is for

A player opens the diagram to answer three questions, in this order:

1. What can I do now?
2. Why can't I do this quest yet?
3. What leads here, and what comes after?

Today every box looks alike, and color means three things at once: text is difficulty, borders are state and lines are
the kind of relationship. In the new design each one has a single job.

| Part of the diagram | Says |
|---|---|
| Header strip and border | The quest's state |
| Title color | Questie's usual difficulty and quest type colors |
| Line color | Progress: done, now or not yet |
| Line pattern and label | The rule: required, choice or optional |

## Quest cards

A card has a header strip with the state in words, and the quest title below it.

![Every state](journey-chain/every-state.png)

| State | Header text | Icon | When |
|---|---|---|---|
| Completed | `l10n("Completed")` | `Questie.icons.checkmark` | Turned in |
| Active | `l10n("Active")` | Grey `?` | In the quest log |
| Ready | `QUEST_WATCH_QUEST_READY` | `GetCompleteIcon` | Can be turned in |
| Available | `l10n("Available")` | `GetStartIcon` | Can be picked up |
| Locked | "Locked" (new) | Padlock | An earlier quest in the chain has to be done first, and still can be |
| Missing requirement | What is missing, like "Level: 40" | `Questie.icons.cross` | The earlier quests are done, but the player lacks something |
| Unobtainable | "Unobtainable" (new), or the reason if it is short, like "Race: Human" | Grey cross, card faded | The player can't do it, or not anymore |

- Use Journey's words. `JourneyQuestCategories.Get` already returns the category, a short reason and the state name.
- The title is `QuestieLib:GetColoredQuestName` with the level, also on completed quests.
- Active and ready quests get the gold highlight.
- **Unobtainable is Journey's word**, and it follows Journey's own category: another quest excludes it, a later quest is already
  done, the event isn't running, or the player already knows what it teaches. The tooltip says which. An earlier version called
  some of these "Skipped", but that raised the question whether they can still be done.
- **That goes for everything behind it.** After choosing the Aldor, all quests that need the Scryers are unobtainable, not only the
  first one. Journey says "after ..." for those. Quests after an event or a daily stay locked, since those come back.
- Quests of a later phase are unobtainable too, with "Not available yet".
- A missing profession is the exception. Journey counts it as unobtainable, but the card shows "Leatherworking (225)" with the red
  cross, because the player can still learn it.

### Locked or missing something

These are different for the player. Locked means "do the earlier quest". A missing requirement means "the chain is waiting for
you". Both cards are neutral grey. The padlock and the red cross tell them apart.

**If both apply, the card is Locked and says nothing else.** The rest is in the tooltip. Otherwise a low-level player sees
the same level on every card in the chain. Below, the player is level 29. The chapters need level 30 too, but only the quest
that leads to them says so.

![Level 29 in the Welcome to the Jungle chain](journey-chain/locked-or-missing.png)

`IsDoableVerbose` checks the level before the earlier quests, so its first reason isn't enough here. The prototype goes
through the full list of requirements instead.

We tried slate blue cards, and red words with a red padlock. The blue took a moment to understand, and the red was hard to
tell from Questie's orange titles.

### Requirement text

Write a missing requirement like Journey's quest details do, with `JourneyDetails.GetFactText`: a sand-colored label and a
white value. It names the exact requirement, so "Race: Human" and not "Race requirement". Professions need no label:
"Leatherworking (225)" is clear.

Some texts are too long for the header. Take these steps in order until it fits:

1. Hide the quest type icons in the corner. The title color or the level already shows the type.
2. Show only the value. Never do this for a reputation, because its label is the faction.
3. Cut the text off. The tooltip has all of it.

With 204 wide cards, step 3 is needed for 50 quests on Forever, mostly long lists of races. That is for English.

**Later polish:** go through this for all languages. Showing icons after the label, like "Races:" and "Classes:" with one
icon each, may work better than long lists of names. Wider cards are another option. This doesn't need to hold up the rest.

![The longest requirement texts](journey-chain/long-requirements.png)

### Quest type

Use Questie's own marks: green for events, blue for repeatable and red for PvP. An available, active or ready quest shows it as its
state icon. Any other card shows the mark small in the right corner of the header.

**Dungeons and raids** always show their swirl in that corner, blue for a dungeon and green for a raid. A purple `!` next to
"Locked" looked like something to pick up. Use the copies in `Icons/Journey`, `JourneyIcon.DUNGEON` and `JourneyIcon.RAID`, which
every client has.

Class, race and profession quests have an icon in the same corner. Show at most two classes or races as icons. With more, the
icons fill the header and the text says it better. Group quests need no icon, because the title already has a `+`.

### Size

| Part | Size |
|---|---|
| Card width | 216, or 264 for a card with several versions |
| Header strip | 22 high, text in `GameFontHighlightSmall` |
| Title | `GameFontHighlight` (12), up to two lines |
| State icon and corner icons | 18 |

Class, race and profession icons were hard to make out on smaller cards. The larger title also helps red and orange, which
are the hardest title colors to read.

### Versions of a quest

The game has several versions of some quests, which all have the same name. Without quest IDs, which are off by default, they looked
like the same row four times. So the name is only there once, and each row says where its version starts:

![Versions of The Great Outdoors](journey-chain/camping.png)

- If two start in the same zone, the rows say who starts them, or else for which class or race they are. On Forever, the zone is
  enough for 30 of 44 such quests.
- For a few, like the turn-ins of battlegrounds, nothing helps. They keep their name on every row.
- "any" in the corner means that one of them is enough.
- **Once one is done, it has the check, and the others are faded with a grey cross.** The game completes all versions when one is turned
  in, so Questie alone can't tell which one it was. The history of the Journey can. If it doesn't know, all of them count as completed.

### The tooltip

The card says what the state is. The tooltip says what to do about it:

- **Who starts the quest and where**, with coordinates. For a quest in the quest log it is who to turn it in to.
- **All quests it still needs**, in the same words as the labels of the joins. Those that are done have a check. Behind the others
  is the quest the player can do now to get there, since several quests in a row often have the same name.
- What else is missing, like the level. What the player has isn't listed.

**Shift+right-click shows that person on the map**, with the same flash as "Show on Map" in the Journey. The chain and the Journey close,
because both would cover the map. A quest that starts from an item has nowhere to go, so its tooltip doesn't offer it.

![The tooltip of a locked quest](journey-chain/tooltip.png)

### Compact cards

The checkbox "Compact View" makes completed and unobtainable quests one line high. All other quests keep the full card.

![Compact cards](journey-chain/compact.png)

## Lines

| | Meaning |
|---|---|
| Green | The quest is done |
| Gold | You can do the quest now |
| Grey | Not yet, because it is locked or you miss a requirement |
| Solid | Required |
| Dashed | A choice, with the label "Any" where it joins or "Only one" where it splits |
| Dotted | Optional, with the label "Optional" |

### Which color a line gets

1. **A line has one color, that of the quest it leads to.** Between two quests with nothing else attached, the whole line
   has that color, not only the arrow.
2. **It only fades where a branch leaves a shared line.** The shared line has the color of the quest it comes from. Each
   branch starts in that color and fades to its own.

Joins work the other way around. Each line into "Requires all 3" is green if the quest it comes from is done, and grey if
not, so the player sees which parts are missing. Where such lines run together, the shared part is green once enough is done: all
of them, or just one for a choice.

If only one branch is showing, there is no shared line and rule 1 applies.

![Lines up close](journey-chain/line-joints.png)

### Labels

The labels replace the legend. Every relationship of the PR has one, except the plain "finish this first". They have to say the
same as `QuestieDB.IsDoable`, which decides whether a quest is available:

| In the PR's legend | In the new design |
|---|---|
| Pre Quests | Solid line. "Requires both" or "Requires all 3" if it needs several. |
| Breadcrumb Quests | Dotted line with "Optional", or "2 optional" where they join |
| At least one | Dashed lines that join in "Any" |
| Exactly one | The same where lines join, since one quest is enough either way. Where they split: dashed lines from "Only one". |
| Parent to child quest | Solid line with "While in quest log" |
| In your quest log or finished | Solid line with "Once accepted" |

**Every join says one thing.** Some quests need one quest and also one of two others. "Requires 2 of 3" was wrong for those, since
one of the three is always needed. The choice has its own join now, which leads to the other one:

![A choice beside a quest that is always needed](journey-chain/two-joins.png)

**A quest that only names the next one isn't needed.** `nextQuestInChain` hides a quest once the next one is accepted, but the next
one doesn't require it. So it is optional, like a breadcrumb. About 280 quests on Cata and MoP have only that connection.

**If versions of a quest need different quests, any of those is enough**, because the player only does one version.

**"Only one" matters most**, although it is rare. Without it, it looks like the player can do both quests, and doing one locks
the other. It only shows where the player has a choice. If the two quests are for different races or classes, the character
decides, and the cards already say which:

![A split where the player can only do one quest](journey-chain/only-one.png)

**A parent quest only has to be in the quest log**, and its children are gone once it is turned in. The line is gold as soon as
the child can be done, also while the parent isn't finished:

![A child quest that is gone, because its parent was turned in](journey-chain/parent-quest.png)

![A choice between two quests, one of them unobtainable now](journey-chain/choice.png)

### How to draw them

The art is in [journey-chain/art](journey-chain/art). It is white, so `SetVertexColor` gives it any color.

- **One texture per segment**, also for dashed and dotted lines. `SetTexture(path, "REPEAT", "CLAMP")` repeats the pattern
  and `SetTexCoord` sets the length. For vertical lines, use the eight-value form to turn it. Today every dash is its own
  texture: Camping 101 used about 4,700.
- **Two layers.** Each segment has a shadow and a core. Draw all shadows on a lower layer than all cores. Otherwise the
  shadow of one line darkens the line next to it, and every corner needs its own fix.
- **Whole pixels.** Make the core an even number of screen pixels, and round every position and size to pixels. Measure from the
  screen and not from the window, which can sit between two pixels itself. Otherwise thin edges get lost at some positions when
  the player pans or moves the window.
- **Card borders are four edges.** A border texture behind the whole card shines through while the card is dimmed, which makes gold
  cards look olive.
- **Below the cards.** Put the lines on a lower frame level than the cards, so the start of a line never covers a card.
- **Fade with `SetGradient`**, along the neck of a branch. The prototype keeps the first quarter in the old color and
  reaches the new one just before the arrowhead. `SetAlpha` has no effect on a texture with a gradient.
- **Dim by color, not by alpha.** Mix the color of a dimmed line towards the background and keep it opaque. With a lower alpha, the
  spots where lines overlap are brighter than the rest. `SetFlattensRenderLayers` doesn't help, because every texture is still
  blended on its own. Labels work the same way, or the line behind them shows.
- **Longer necks.** 38 between two cards, 30 above a join and 46 below it. Shorter ones leave no room for the fade.
- **More room for labels.** 62 between two cards with a label beside the line, so the label keeps clear of the cards, their glow
  and the plus or minus.

The picture above is from the prototype at 7x zoom. Its joints are clean in every direction.

## Highlight

One small texture, `chain-glow.png`, with fading corners and edges. `SetTextureSliceMargins(24, 24, 24, 24)` keeps the
corners intact at any card size. Blizzard's API documentation lists it for all six supported clients. Use it with
`SetBlendMode("ADD")`:

- **Gold** around active and ready quests.
- **Soft white** around the card under the mouse.

The selected quest has the same white glow at half the size. How big the glow is tells whether the mouse is on the quest or it is
only selected. It grows and shrinks between the two sizes in about 0.1 seconds. A plain white border was clear too, but looked cheap
next to the glow.

Nothing moves on its own. A slow pulse on quests that are ready for turn-in was too much: the gold glow is enough.

Hovering a quest shows how it fits into the chain, with three levels of brightness. Nothing moves.

| Brightness | Quests |
|---|---|
| 100% | The quest and everything that leads to it |
| 60% | Everything it leads to |
| 25% | The rest |

**Moving the mouse from card to card must not flash.** The path stays lit for 0.25 seconds after the mouse leaves a card, which is
enough to cross the gap. Brightness changes gradually, and quests on both paths don't change at all. The plus or minus counts as
part of its card, and also lights the branch it collapses.

**Sweeping the mouse away ends it at once.** More than 30 to the side or 70 up or down from the card, the light lets go
immediately and fades back in 0.15 seconds instead of 0.4. Chains go from top to bottom, so a mouse going sideways has usually
left, while one going up or down is on its way to the next quest.

![Hovering a quest](journey-chain/hover-path.png)

## Selecting and collapsing

These are two separate things. An earlier version did both with one click: selecting a quest also hid and folded others. The
diagram jumped with every click, and branches the player had opened closed again.

**Selecting a quest never moves anything.** A click only moves the small glow, which decides what "Collapse others" keeps. We
tried keeping the path lit after a click, but nobody noticed, and hovering does it better. Right-click opens the quest in Journey.

**Only the player collapses and expands.** The first quest of a branch has a small minus where its lines leave the card.
Collapsing turns the branch into one card with a plus, and changes nothing else.

- A branch is a quest and everything that can only be reached through it. It ends where other branches join.
- The minus stays under the mouse and becomes a plus. The other cards of the branch slide into the first one in 0.2 seconds, and
  come out of it again when expanding.
- Only what changes moves or fades. All other cards and lines stay as they are.
- A collapsed branch shows its progress, like "2 of 4", and a quest the player can do now. Without one, it shows the next quest
  in the row, or the first quest if the branch splits up.
- "Collapse others" collapses the branches that don't belong to the selected quest, and every plain row of five or more quests
  before it. There is no minus for such a row, because one on every card would be clutter. "Expand all" opens everything.

![Other branches collapsed](journey-chain/collapsed.png)

**A chain opens whole if it fits in the window** in at least 80% of its full size. Otherwise it opens like after "Collapse others".
Every quest is always there, open or in a collapsed branch, so there is no hidden part to look for.

## Moving around

It works like an online map:

- **The mouse wheel zooms**, towards what is under the mouse. 100% is the largest. The smallest is where the whole chain fits. So the
  player gets to another part of the chain by zooming out, and in again there.
- **Dragging moves the chain**, also when it starts on a card. It only counts as a click if the mouse moved less than 4 pixels.
- **There is no wall at the edge of the chain.** The outermost cards can be moved to the middle of the window, so every card can be
  looked at comfortably. They can't be moved past it, so the chain never gets lost.
- The footer has the same as buttons, with `[ ]` to show everything. The percentage goes back to the selected quest in full size.

![Camping 101, zoomed out](journey-chain/zoomed-out.png)

Zooming only scales the frame that holds the chain. Lines, edges and cards are put on whole pixels again in every frame, so they stay
sharp at every size. That takes about 1.4 ms with 63 cards and labels. Small text is a bit wider than in full size, so a long name can
end in "..." when zoomed out. Everything is measured in full size, so the chain never changes while zooming.

## The footer

![The footer](journey-chain/footer.png)

- **How far the player is**, like "9 of 19 done". Quests the player can't do don't count, or the chain could never be complete.
- **"3 available" goes to the next quest the player can pick up**, and selects it. "1 in quest log" does the same for those. A quest in a
  collapsed branch leads to the card of that branch.
- The buttons look like the labels in the chain: a dark box with a thin border. The red ones of the game drew more attention than the
  quests. "Collapse others" and "Expand all" have the minus and plus of the cards, since they do the same for many at once.
- The magnifying glasses are Blizzard's `common-icon-zoomin` and `common-icon-zoomout`, which every supported client has. `chain-fit.png` is
  made to match them (`art/make_art.py`).
- "Compact View" has the checkbox of the game's settings (`SettingsCheckboxTemplate`), like Questie's options. Each client draws it in its
  own style.
- In a narrow window there is no room for the progress.

## Layout

- Show only the player's faction, as the PR does now.
- Quests without follow-ups stack under their parent, with a short tick to each. This saves the most width.
- **Show every quest.** No quest limit, and no quest left out without saying so. See "Quest limit" below.
- **List versions of one quest in one card.** Some quests exist several times, for example once for each place that offers
  them. They have the same name and exclude each other, so the player only ever does one. The card has one header, one row
  for each version, and says "any 1 of 4".
- Put many quests that follow the same quest in columns, each with a line down its left side. Do the same above a quest that
  needs many others.
- Keep the window at one size, 1050 by 680, until the player resizes it. Four out of five Classic and Forever chains fit
  without scrolling.
- A larger chain scrolls with the mouse wheel or by dragging, and opens at the selected quest.

### How quests get their place

`JourneyChainLayout.lua` places any chain, in five steps:

1. **Rows.** A quest goes one row below the lowest quest it needs. A quest that starts the chain goes right above the quest it
   leads to.
2. **Stacks.** Three or more quests that lead nowhere stack below their quest. Five or more that are only needed for one quest
   stack above it.
3. **Order.** Sort each row by the average place of the quests it is connected to, up and down the chain a few times. Keep the
   order in which the fewest lines cross.
4. **Columns.** The method of Brandes and Köpf: line every quest up with the middle one of its neighbors, and give long lines
   priority. Rows of quests and long lines come out straight.
5. **Lines.** Forks run in the upper part of the space between two rows, joins in the lower part. Lines that would overlap get
   their own lane.

Five rules keep the lines easy to follow:

- **Quests that need the same share one join.** The lines meet once, with one label, and split again below it. With a join for
  each quest their lines would cross. This alone removed nearly all crossings on Classic and Forever.
- **A line to a join never shares its way with another line.** If a quest leads straight down and is also needed for a join, the
  line to the join leaves the card beside the other one. If it branched off the line down, the quest at the end of that line would
  seem to need the whole join. This is common: 15 quests on Forever and over 250 on MoP were drawn like that.
- **A line that would run across its neighbors** on the way from a fork to its join goes down first, and turns at the height of the
  join.
- **Lines that still cross** leave a small gap in the vertical one. Two chains on Classic and two on Forever need this.
- **The start and the end of a chain are centered** on the quests next to them, if there is room.

![The Mithril Order](journey-chain/mithril-order.png)

An offline test placed every chain of all six versions, both whole and with different branches collapsed. No cards overlap, no quest is
lost, no line runs through a card and no lines cross without a gap. Another one compared what the chain says with
`QuestieDB.IsDoable`, for every quest and for many combinations of finished quests. What is left are quests that Questie hides, a few
turn-ins of battlegrounds, and gaps in the data.

### Camping 101

This chain has 101 quests on Forever and was the worst case for the diagram: over 10,000 units wide. With versions in one card
and in columns, everything an Alliance player can see of it fits the width of the window.

The same chain with the last branch collapsed:

![Camping 101 with a collapsed branch](journey-chain/camping-collapsed.png)

It isn't the only one. On Forever, 506 quests are versions of just 133.

Research Access has the most options of any Forever quest, any one of 40:

![Research Access](journey-chain/many-choices.png)

### Quest limit

The PR stops at 64 quests. **That is too low:** the Camping 101 diagram has 70. The prototype has no limit. Chains over 64 quests,
counted for the Alliance and all classes:

| | Chains over 64 quests | Longest | Slowest to place |
|---|---|---|---|
| Classic | 3 | 94 | Under 20 ms |
| Forever | 4 | 73 | Under 25 ms |
| TBC | 5 | 190 | Under 100 ms |
| Wrath | 12 | 190 | Under 100 ms |
| Cataclysm | 29 | 235 | Under 100 ms |
| Mists | 33 | 1,035 | About 500 ms |

In the Forever client, opening takes 8 ms for Welcome to the Jungle and 31 ms for Camping 101, drawing included. **Drawing the
largest Mists chains is not tested in a client.** Whole, the largest one is about 33,000 units wide, so it needs its
branches collapsed.

## Colors

Fill, border, header strip and header text for each state, from 0 to 1.

| State | Fill | Border | Header strip | Header text |
|---|---|---|---|---|
| Completed | .075 .09 .065 | .255 .376 .227 | .10 .17 .07 | .56 .75 .47 |
| Active, ready | .115 .095 .05 | 1 .82 0 | .30 .21 .03 | 1 .82 0 |
| Available | .10 .085 .05 | .66 .54 .21 | .21 .16 .05 | 1 .82 0 |
| Locked | .07 .07 .072 | .27 .27 .28 | .13 .13 .135 | .70 .70 .70 |
| Missing requirement | .07 .07 .072 | .34 .34 .35 | .17 .17 .175 | From `GetFactText` |
| Unobtainable | .06 .06 .062 | .19 .19 .20 | .09 .09 .095 | .75 .75 .75 at 60% |

Unobtainable cards also show the title at 60% opacity. Keep the fill close to black behind the title. A lighter
grey makes red titles harder to read: red has a contrast of 4.9 on the fill above, and 3.1 on a medium grey.

## Left out on purpose

- **Creature portraits.** Only about a quarter of Classic and Forever quests have one obvious creature.
- **Objectives and quest rewards.** The diagram is about the quests themselves, and the reward data has gaps.
- **Level, XP and reputation in the footer.** Nice, but too much for now. XP can go in the tooltip.
- **The chain as a list with branch lines.** A good idea for Journey's details: [journey-chain-rail.md](journey-chain-rail.md).

## Still open

- **Showing only one version of a quest.** Each profession in Camping 101 would be one small card instead of four rows. It is much shorter, but it
  hides quests, so it needs the team to agree first.

## Check before merging

- **Check it in the Mists client before releasing.** Nothing of it has run there, and Mists has by far the largest chains:
  - Open 29547 and 29611. Each has over 1,000 quests, and placing them takes about half a second offline. In the client the game
    stands still for that long, and drawing comes on top. If that is too much, place them in a coroutine with the ThreadLib, or
    bring back a limit.
  - In a few very large chains from TBC on, two unrelated lines can end at the same spot and look connected.
  - "While in quest log" isn't shown where such a line leads into a join with others. 21 quests each on Cata and MoP have that.
  - Try collapsing, hovering, dragging and zooming in one of them. Every card is placed again in every frame of a zoom.
- The drawing was only tested in the Forever client at one UI scale. Check the lines and the glow in the other clients and at other
  scales.

## The prototype

It is in the addon and opens for any quest with the chain button in Journey.

| File in `Modules/Journey/Details` | What it does |
|---|---|
| `JourneyChainStatus.lua` | State and requirement text of a quest |
| `JourneyChainPlaces.lua` | Who to go to for a quest, and what to call its versions |
| `JourneyChainTooltip.lua` | The tooltip of a quest |
| `JourneyChainLayout.lua` | Where cards and lines go. Makes no game calls. |
| `JourneyChainCamera.lua` | Which part of the chain is in the window, and how large. Makes no game calls. |
| `JourneyChainCard.lua` | Draws one card |
| `JourneyChainFooter.lua` | The progress and the buttons below the chain |
| `JourneyChainLine.lua` | Draws one line |
| `JourneyChainView.lua` | The window, mouse, light and movement |
| `JourneyChainDiagram.lua` | Finds the quests of a chain and what each one needs, and opens the window |
| `JourneyChainTestButtons.lua` | The test chains beside the window. Delete it before merging. |

The drawing code of the PR is gone. What is left of it is `JourneyChainDiagram.Build`, without what only the old drawing needed. It
still finds the same quests and connections: compared for every quest of all six versions, for both factions and a neutral player.

The new texts still need translations.
