---
status: settling
---

# Elements — the pool: an element is an income you bank and spend

> Part of the elements design set; hub and file map: [../elements.md](../elements.md).
> A target model, not built: what is built is in `docs/domain/`. Owner calls are dated and quoted; a pass reading or a pass pick says so, and a pass pick is tentative.
> The income, the free built-in element and the shelving of recoil are recorded in ADR [0103](../../adr/0103-an-element-count-is-an-income-into-a-banked-pool-spent-at-the-strike-the-only-price-of-a-thrown-element-and-recoil-is-shelved.md).
> How a volley and a swing lay an element out (stacks, a swing's reach, the end of the element ammo types) and the AI's habit are recorded in ADR [0104](../../adr/0104-a-volley-and-a-swing-carry-an-element-as-settings-of-the-attack-a-volleys-stacks-ride-every-arrow-a-swings-are-its-addons-and-the-element-ammo-types-go.md).
> A volley has no reach of its own, and only a hit's own landing plants its stacks, in every attack mode: ADR [0105](../../adr/0105-a-volley-has-no-reach-of-its-own-only-a-hits-own-landing-plants-its-stacks-chains-stay-unbounded-and-a-node-that-went-off-in-this-hit-takes-no-stack-back.md).
> A banked element as one concept with two facets, the bank's cap of 30 and a swing that remembers its reach: ADR [0108](../../adr/0108-element-pool-corrections-a-banked-resource-is-one-concept-with-two-facets-an-element-banks-cap-is-30-and-a-swing-remembers-its-reach.md).

## An element count is an income (owner, 2026-12-22)

**Each element is a pool on the entity: at turn start it gains the element's
count, what is unspent holds over, and a point loaded onto an attack is
spent.** Owner, 2026-12-22, the lean: *"carryover between turns (basically a
"current: X; per turn gain: Y" …) makes more sense, and also limits the
(often quite large) impact the Elements may have and make choosing it (for
either the first, or second attack …) more of a tactical decision whereas
Aspects then function more as a "slap these on whenever, go crazy bro; when
you got it, flaunt it" type of deal"*; and the call, once the shape was drawn
out: *"I agree fully with your analysis, for giving Elements their
characteristic shape different from Aspects, including the costs model"*.
The pool's working name is **Flux** (owner, 2026-12-11: *"Elemental "Flux"
(or whatever name) as a currency. Like can be gained and spent, e.g. an
entity has N fire element (stat) then on turn start gets +N Fire flux"*); the
name is not a call.

It is what sets the class apart from aspects. Owner, 2026-12-22: *"Elements
are the stronger, more concentrated version of Aspects, and mostly relate to
proliferation (or concentration) when applying damaging or status effects on
Hit"*. An aspect is a cap read whole by every action (owner, 2026-10-01,
#1289: *"nothing was really consumed, the budgets just indicate the max"*).
The pass's table, which the owner agreed to on 2026-12-22:

| | Aspect | Element |
|---|---|---|
| The count is | a rate: every AP-costing action reads it whole and nothing is consumed | an income: +count a turn into a pool that holds over |
| Scales with | how many actions a build takes | how long it waits |
| Decided | while preparing (a reload, a swing's upgrades) | at the moment of the strike |
| Buys | the payload a hit carries | the geometry it lands in: the disc, the arcs, the concentrate |

- **One coin, a flat price, every attack mode.** A point costs one point
  whoever throws it; what it buys is the ladder a shape already has
  ([casting.md](casting.md) § Shape and ride).
- **A banked point buys the throw itself.** The count no longer caps one
  attack's load. Owner, 2026-12-22: *"the hard per turn cap is lifted and
  replaced by actually having higher rungs be reachable at all (at worst
  waiting some turns to save up enough)"*. So 1 in an element throws a
  1-point shape, which spends it until the next turn start, or holds for the
  3; 3 in one element buys the 3-point shape every turn or holds a turn for
  the 6.
- **One attack's load has no top of its own: the bank's cap is the limit.**
  With the cap at 30 one attack carries up to 30 points: Lightning reaches
  level 7 (its levels cost 1, 3, 6, 10, 15, 21 and 28 points), and a shape, a
  volley's stacks or a cast's ride run to 30. Shown those numbers and asked
  whether one attack's load should have a top of its own, the owner,
  2026-12-25: *"No top, the bank is the limit (Recommended)"*. As the option
  was put to him: what you banked is what you can throw, one rule and no new
  knob, and one very big strike is possible. Not taken: a top of 10 points on
  one load as a new knob, and keeping the bank at 10 (ADR 0108).
- **The pool has a cap of its own, 30, and the count is not it.** Owner,
  2026-12-22: *"the pool would need to get the setting to not cap on
  overflow (like a "1/3" stat value, read as "current 1, per turn +3", would
  need to allow 4/3 when they get +3 next turn, not clamp it to 3"*. Asked
  on 2026-12-24 whether banked points should have a cap at all, the owner:
  *"no cap. or a high cap like 30."* and, in the same answer, *"a pool stat
  not capping is a real smell"* (the whole answer: § One concept, two
  facets, and the pool's name). The pass's reading, which the option he
  then picked carried as its first fix: the cap is 30, flat, the knob it
  already is, since he calls an uncapped pool a smell in the same answer.
  The pool stays a pool: what is banked never passes its cap (ADR 0108).
  The owner on banked element stock, said of element arrows in a quiver:
  *"storing 1000 heat arrows sounds like bad juju"*.
- **A run starts with one turn's income** (pass pick): an entity holds its
  count on its first turn, so an element can be thrown from turn one.
- **A point is spent at the launch** (pass pick): loading an attack shows
  its points as held back, and arming, editing or cancelling costs nothing.
  An attack that launches has paid, whatever it hits.
- **No point is spent on nothing** (pass pick): where a ladder has gaps the
  forge steps rung to rung (Lightning's 1, 3, 6, 10 and on), and a pool too short
  for a remembered load arms what it can, ride given up first, on the rung
  below; the load comes back whole as the pool recovers.
- **The scale is 0–5.** Owner, 2026-12-22: *"The 0..5 magnitude shape does
  still work, though saving it means some exceptions (e.g. up to 10 for
  ultra late game or rare specialisations / Keystones) might also not be the
  worst"* ([counts.md](counts.md) § The count is supply).
- **Throughput does not scale with the number of attacks** (pass reading):
  +count a turn whatever the swings, casts or arrows, where a per-action cap
  gives count × actions. One rule covers a volley.
- **Why it is not mana again** (pass reading; ADR 0045 retired a per-entity
  pool with a per-turn gain, and #1375 holds the bar): every attack mode
  spends the one coin, and the ladder always sells a bigger shape, so a small
  income is a slow fuse and a full pool is never idle. It is also the revisit
  the owner left room for on #1583 (2026-10-12, of a shared per-cast points
  pool: *"so i think no pool for now … can always revisit this"*).

## What a spell is built with is free (owner, 2026-12-22)

A spell's authored element is part of the spell: free on every cast, and the
forge may swap it or extend it. Owner, 2026-12-22: *"i think free and
swappable, and also extendable e.g. maybe there's cases where achieving rung
3, given the player's budget, would be doable if the spell starts out at 1~2
(1~2⇒3) but not if it starts off with 0 (cost of 0⇒3 too high for budget
perhaps). like "a Firecracker spell? likely loads Fire on it by default.
adding more? synergy! due to.. cost reduction‽ oh you want to take out the
fire and make it Lightning instead? interesting choice, now it will.. do
zappy things instead boom-y things" (or whatever)"*.

- **The pool pays for what the forge adds**, and for a different element
  swapped in ([forge.md](forge.md) § The forge, "A spell carries at most one
  element").
- **Extending is cheaper than starting** (pass reading of how the owner's
  *"cost reduction"* prices): the built-in points count as already loaded,
  and the forge pays the difference to the rung it wants. A spell built with
  3 points of Fire (rung 2) reaches rung 3 (6 points) for 3.
- **Not taken:** billing the built-in element. Owner, 2026-12-22: *"Billing
  introduces a "required" min amount (and if adding an option to remove it
  for a cast, might as well include nothing by default)"*.

## Recoil is shelved (owner, 2026-12-22)

The pool is the only price of a thrown element; a throw leaves nothing on its
own source. The owner's words and what is kept of the idea:
[recoil.md](recoil.md).

## Ranged spends at the shot, by the volley (owner, 2026-12-22)

The element leaves the quiver: no arrow is an element's, a reload mints none,
and the pool is spent when a volley is fired. Owner, 2026-12-22: *"the Element interaction
with Ranged needs a revision but i think that is a welcome revision and can
only relieve stress/friction the 11-09 designs still held"*. It answers the
owner's own question of the same day: *"do we alter the just described
mechanics to be inactive for Ranged's Reload mechanic BUT instead be active
for Ranged actually firing?"*. Reload stays the aspect verb. Owner,
2026-12-23, on how a ranged turn runs: *"reloading fills the quiver, then
based on what arrows you got you can pick a target and set up a volley"*;
the element is picked in that last step, with the quiver already known.

So an element is banked in one place, the pool. The quiver holds arrows
across turns and the pool holds points across turns, and nothing turns a
point into an arrow. Owner, 2026-12-23: *"So no double ways of saving up
fire reach or heat riders for ranged -- the fire pool is spent directly onto
the volley instead of being used to add some kind of fire/heat arrow to the
quiver."* What an archer can save of an element is bounded by the pool's
cap, never by a quiver bin.

- **The volley is the unit that pays**, not the arrow (owner, 2026-12-22,
  asked per arrow, per volley or part of one: *"per volley sounds best or..
  it depends"*).
- **A volley has one element setting, its stacks, and no reach of its
  own.** Owner, 2026-12-24, picking *Remove it from volleys*: *"I see this
  as a double up issue: if arrow has reach of its own *and* plants *and*
  possible triggers a go-off (which iirc adds to its reach), that's a lot.
  Consider.. removing eigen-reach of the arrow so to say and only let it
  contain Heat riders. So a landing would apply Elemental rider, Aspect
  Rider(s), and damage."* An arrow lands on its target; what spreads a
  volley is the go-offs its stacks set off
  ([go-offs.md](go-offs.md) § The trigger and what a go-off pays).
- **Stacks ride every arrow.** A point of stacks puts 1 stack on every
  arrow in the volley. Owner, 2026-12-22, picking *Stacks ride every
  arrow*: *"heat arrows don't exist but the Fire could instead be spent on
  … +Heat stacks riding each arrow in the volley. most symmetric option and
  no 1:N cost tuning needed for Fire -> (separate) Heat arrows"*. Worked:
  10 arrows at a bare leaf (T 2, so it primes on its third stack) with 1
  Fire point on stacks is 10 Heat over the volley; the leaf primes at the
  third arrow and the rest land on primed ground. No shot of a leaf is
  taken up by an element, and there is no arrows-per-point rate to tune.
- **Only an arrow's own landing plants the stacks**, the rule every attack
  follows for its elemental stacks ([go-offs.md](go-offs.md) § The reach
  rule). The nodes a go-off reaches take the arrow's damage and its aspect
  stacks (its poison, say), the go-off's own damage and its +1, never the
  volley's stacks. Owner, 2026-12-24: *"Main target gets the heat,
  surroundings only get it from being on the receiving end of explosions
  but do not get the Heat riders of the OG arrow. Sounds reasonable still
  while yet allowing some proliferation besides the primary target just a
  lot slower"*.
- **One stack element a volley**, as a cast's ride holds one. This ends "no
  cap on elements per volley", the pick of 2026-11-09.
- **An arrow is an aspect and an element at once**: a poison arrow in a
  volley with Heat riding plants its poison and its Heat.
- **The element ammo types go**: the Fire, Ice and Lightning arrows, their
  bins in the quiver and the reload that minted them.
- **Ice on a volley plants Cold**, as any element's points plant its
  stacks. Owner, 2026-12-22: *"making ice reach have them apply cold stacks
  is a good idea too, fits. enough hits would freeze up a node and the next
  blade node that hits it would guaranteed shatter it"*.
- **What bounds it** (pass readings): what a node holds
  ([terrain.md](terrain.md) § The threshold model: 6 on a leaf at stake 1), the pool's
  own cap, and the yield knob below. The stacks land on the target alone,
  so what surrounds it warms only by the go-offs they set off.
- **What a price should track** (owner, 2026-12-11, a lean): *"Should likely
  scale with the total effectiveness of your investment. If the payoff is
  on-hit then many-hits spells should cost more or get less for the same
  input i guess"*. Pass pick: a point plants 1 stack on every arrow, and
  the stacks a point plants is a knob, turned down if play asks for it
  (§ Open, "What a point yields").
- **The Scout action carries no element** (pass pick): no stacks. Scout arrows
  in an ordinary volley take its stacks like any arrow.
- **Not taken** (owner, 2026-12-22): a point buying one element arrow
  (*"consider that volley but also 30 plain arrows in there. the 1 Fire
  point spent to add fire reach does ∞ more than the two spent on gaining 2
  Heat arrows"*); a point buying several (*"1 Fire spent on Heat arrows would
  give >1 arrows, like N (ballpark.. 5 or so?) per Fire spent? or a dynamic
  value, or whatever feels right"*, the owner's other shape, passed over for
  the one with no rate to tune); and stacks planted once per node whatever
  the arrow count, the weak deal the first quote objects to.
- **How many volleys a target takes in a turn** (two, a stat; owner,
  2026-12-23), and what that cap is for, is in
  [../combat_system.md](../combat_system.md) § The volley cap is per target. A
  bill per volley leans the same way as that cap: splitting one volley into
  two pays for its stacks twice.

## A swing: reach on the swing, stacks as addons (owner, 2026-12-22)

A swing has a reach: one setting on the swing, an element and a rung, paid
by the ladder once per swing, and every contact lands in the shape. Its stacks are the element addons ([forge.md](forge.md) § The forge),
paid 1 point each from the addon's element. The free copy of a primed source
node stays as it is. Owner, 2026-12-22, picking this over addons alone and
over leaving it: *"option 1. but possible also needs their own design issue
to work out the remaining details"*.

Reach is one setting on the attack, a cast's shape or a swing's reach, and a
volley has none (§ Ranged spends at the shot, by the volley). Stacks are a
setting on a cast and on a volley, whose hits nobody places one by one; on a
swing they are addons, placed on the vertices that carry them (pass wording).

The remaining details, each a pass pick listed to the owner on 2026-12-22
unless it names a later call:

- **Each contact spreads its own hit**, and shapes that overlap each land.
  A swing whose three contacts touch two neighbouring nodes lands on both
  three times and on what surrounds each.
- **A reach adds to a vertex's primed copy of its own element** and fires
  beside one of another element, the add-up law a cast's shape follows on a
  primed node (ADR [0084](../../adr/0084-an-element-does-two-things-on-a-cast-shape-and-ride-and-a-shape-composes-with-the-nodes-go-off.md);
  owner, 2026-11-11, of a burning blade on a burning node: *"a *bigger*
  explosion instead of 2 explosions"*). A vertex whose copy is not primed
  takes the reach as if it copied nothing.
- **An addon keeps its blade-size cost** beside its point. Its stacks land
  on the node its vertex touches and never on the copies its contact's
  reach makes: elemental stacks plant by contact only (owner, 2026-12-24;
  [go-offs.md](go-offs.md) § The reach rule).
- **A swing may mix addon elements**, Heat on one vertex and Charge on
  another, and its reach may be a third; each draws its own pool.
- **Ice gives a swing no reach**: its points buy Cold addons. The
  owner's words are under Ranged above; the touch that then breaks the ice
  is [frozen.md](frozen.md) § A blade on Frozen, and what breaks the ice.
- **A swing remembers its reach, as a volley remembers its stacks** (the
  owner's call, 2026-12-24, picking *"Yes, as a volley does
  (Recommended)"*): a new blade starts with the reach last set, as far as
  the pools pay it, as a cast remembers its shape and ride. The cost he was
  told with it: a remembered reach spends pool points on the next swing if
  the player forgot it was set, and a reach can land on the attacker's own
  nodes (#1936), so the socket has to be glanced at. It ends the pass's
  pick of 2026-12-22 that a reach is set per swing (ADR 0108). A swing's
  addons are still placed per swing (pass pick).
- **What a swing's shape adds lands at the swing's own share**, a knob,
  shipped equal to a cast's.

## The AI spends its pools (owner, 2026-12-22)

From a difficulty tier up (a knob), the AI loads the largest reach and stacks
its pools afford onto the attack it has already chosen: on a volley, stacks
alone. Owner, 2026-12-22,
picked this (*"option 1"*) over an AI that scores an element load like any
other choice and holds for the next rung, and over leaving AI pools unspent.
It does not save up: banking is the player's half of the design until an AI
pass takes it on. Without it AI archers would plant no element stacks at all,
since the element arrows a reload gave them are gone.

Until the AI places a swing's addons at all (#1269), its swing takes a reach
and no element addons (pass pick, 2026-12-22).

## The pool takes the slot mana left (owner, 2026-12-22)

#1375 holds the slot ADR 0045 left for mana's successor, and the pool takes
it: the issue closes when the pool ships. Owner, 2026-12-22: *"option 1 where
i'm not sure if starter builds get 1 each or 0 (during dev we might put it at
any number, likely higher than final just to see it in action more while
playtesting)"*. So the starter count is undecided, and a dev value above the
final one is expected. Until #1815 settles where counts come from it stays at
1 in each element (pass pick).

## Siphon is not a base verb (owner, 2026-12-22)

Drawing the stacks on a node you hold into your pool was picked from the
pass's extras, and turned down as a card every build has. Owner, 2026-12-22:
*"i think manage is too powerful -- enemy applies terrain to you (spikes some
burn or cold or charge stacks) then you on your own turn just simply eat them
up AND gain something for it? that's way too good of a deal. maybe Siphon
would be best kept as a spell effect of some sorts"*. So it is content, an
effect a spell may carry (the forge's uses are an open set,
[forge.md](forge.md) § The forge), and no part of the pool's rules. Not
taken, from the same extras: a go-off returning what it voids to whoever set
it off, and a different cap and overflow per element.

## One concept, two facets, and the pool's name (owner, 2026-12-24)

**A banked element is one concept with two facets, its gain and its bank,
each a stat a modifier can target.** The gain is the count
(`fire_element`): the stat every "+1 Fire" raises, and the pool's income.
The bank is the pool (`fire_pool`): a second stat beside it, with a cap of
its own, that gains the count at turn start. Nothing clamps the pool to the
count (§ An element count is an income, "The pool has a cap of its own").
The screen reads the two as one thing, "4 banked, +3 a turn".

Two stats an element was the pass's pick of 2026-12-22, on the owner's
brief of that day for the data shape (*"whatever we can decide on later is
the **cleanest** data-wise and type-safety wise"*). On 2026-12-24 the
owner, who had taken a pool for one composite stat (his words are in
[../info_gating.md](../info_gating.md) § Refined 2026-12-24), was asked
whether banked points should have a cap, and answered with the question of
the shape itself. Verbatim:

> no cap. or a high cap like 30.
> and a pool stat not capping is a real smell. though pool stats do have options to how they react to overflows -- clamp, or allow, etc. like `movement` is a poolstat which refills to max at turn start but if you had unspent AP last turn you get some bonus movement points that sit "on top" of your movement pool like say you have 3/3 normally you could get say 5/3, where the 2 extra are lost at turn end if not spent.
> in this project i had more friction of "stats that are actually two stats" e.g. `X` and `X_per_turn`. in my mind, these could be modeled as one stat, where value requests would give the value or per turn value depending on how it is queried, or perhaps targeted too -- when authoring a StatModifier say `+1 X` OR `+1 X per turn` separately. so far we had solved this by splitting it. but to be honest a X_per_turn stat has no reason for existing if `X` didn't exist, and less so the other way around; and additionally: _per_turn implies it would 100% need to be accompanied with subscribing to an `on_turn_started` of sorts that then simply adds the per turn value to the stat's \<value>. we had something going on there to keep it more dry (writing the same "add this to that on turn start" is besides tedious a wasteful risk duplicated logic) but cant recall what the state was today
> so.. what *would* be a good shape here?

He was answered from the code and shown three shapes. What he was told
first: the dry mechanism he recalled is live, each pool's definition saying
how it fills at turn start and one sweep running them all, so nobody writes
a turn-start add by hand; a pool never holds more than its max, movement's
5/3 being a separate surplus bin outside the max; and Fire is already one
concept with two typed facets, health and XP showing the general case of
two numbers a modifier can move, the max and the gain, beside the stored
amount. The owner, 2026-12-24, picked:

> One concept, two facets (Recommended)

As the option was put to him: as built, with two fixes. A modifier moves
the gain ("+1 Fire") or the bank's max separately, and the screen reads one
thing.

- **Fix 1: the max goes from 10 to 30, as a knob**, and the turn panel
  shows the bank as a number (§ An element count is an income, "The pool
  has a cap of its own").
- **Fix 2: a pool finds its gain through its concept**, and not through the
  name `<pool>_per_turn`. `xp` with `xp_per_turn` is tied the same way.

**Not taken** (owner, 2026-12-24, shown both beside the one he picked; the
grounds are the pass's, as put to him):

- **One bank stat an element, whose value is the gain**, his composite. It
  needs a second kind of stored stat beside the pool, because every pool
  reader takes the value as the max, and it fits the elements only: health
  and XP have a max that modifiers move.
- **One stat whose modifiers each name the number they move** ("+1 X" or
  "+1 X per turn" on the one stat): a second modifier pipeline inside every
  stat.

Tentative pass picks, easy to change (2026-12-24, none the owner's): how a
concept names its gain facet (an element's is its count; `xp_per_turn`
needs a role of its own), and `health` keeping its rate by name, since
`core_healing` is named for a mechanic and not for the pool it fills.

The pool's stat is named for what it is, `fire_pool` beside the count's
`fire_element`. Owner, 2026-12-22: *"fire_pool sounds like a good name,
though it's currently named `fire_element` right? both have something going
for them tbh"*. Flux stays a working name for what the player reads, and no
stat id uses the word, which already names a step of the rounding rules
(`docs/domain/rounding.md`).

The turn panel shows each pool beside AP, what is banked and what a turn
adds. With a cap of 30 the bank reads as a number (Fix 1 above). The row's
form is a pass pick, tentative: the element's badge, the banked number and
"+N". The forge shows the pool where it shows the count today (pass pick).

## Who reads a pool (owner, 2026-12-24)

What an entity has banked is read by its holder alone; what it gains a turn
is readable once revealed. The rule, the owner's words, the pass's reading
of them and the three places the gain is shown are in
[../info_gating.md](../info_gating.md) § Refined 2026-12-24: an element
pool's bank is its holder's alone, its gain is readable once revealed.

## Open

Nothing below is decided.

- **The starter count**: 1 in each element or 0 (§ The pool takes the slot
  mana left).
- **What a point yields on a volley and on a swing.** A volley has no
  reach, so a point on a volley is stacks alone: 1 stack on every arrow, the
  stacks a point plants being a knob (pass pick, tentative). A swing's reach
  ships at a cast's share. The owner's lean of 2026-12-11 (§ Ranged, "What a
  price should track") says a many-hit attack should get less, and the
  owner floated two ways there on 2026-12-24, neither decided. One is that
  knob turned down: *"maybe 1 Fire doesn't add 1 Heat, maybe 2 Fire is
  needed"*. The other is a rule and no knob, a price that follows the size
  of the volley: *"maybe the Fire investment cost scales with the arrow
  count in some intuitive way"*.
- **An Ice reach for a swing** (a pass idea, 2026-12-22). A blade already
  has Ice's concentrate: a vertex that copies a Frozen source lands once,
  harder, and snaps ([frozen.md](frozen.md) § A blade on Frozen, and what
  breaks the ice). The pool could sell that vertex outright, with no Frozen
  node to copy, as the swing's Ice reach.
- **Harvesting the board's cooling.** Owner, 2026-12-22, an idea: *"the
  board naturally "cools"/"heats" to net 0 for heat-cold temperature, like
  e.g. 1 towards 0 each gaia/world tick, adding a mechanic that harvests
  that 1 when it happens to nodes you control might be something we could do
  something with, like some stored energy. but translating it into Fire/Ice
  budget might be tricky to get right"*. Pass readings of what makes it
  tricky: it pays a holder for being hit, the deal turned down for siphon,
  at a trickle; its size follows how much of a holder's land is warm, not
  the count, so thirty warm nodes would be thirty points a world turn
  against an income of 0–5; and one signed temperature
  ([terrain.md](terrain.md) § Cooling and reading the terrain) yields Fire
  from a node cooling and Ice from one warming, which may be why the owner
  says *"some stored energy"* and not a pool.
- **The name** the player reads. Flux is a working name.
