# Player survival — prototype

## Controls and HUD

- Health: 0–100. Cold, overheating and starvation gradually cause damage.
- Satiety: 100 is full, 0 is empty; decreases with in-game minutes.
- Body temperature: starts at 37.0 °C. Changes gradually according to outdoor
  temperature and exposure to weather, or the indoor air temperature when sheltered.
- Warnings appear for low health, hunger, cold and heat. The HUD is separate
  from the existing hotbar.
- **T:** toggle rapid test time. Normal time defaults to 0.25 real seconds
  per in-game minute (~6 real minutes per full game day). Rapid test time
  uses the old 0.001 interval (~1.44 real seconds per full game day).
  Both run the same survival and weather simulation.
- **F:** eat one selected food item from the hotbar. E continues to plant,
  harvest and interact with the world. Food tooltips and the survival HUD
  show the nutrition value, and a short message reports consumption.
- **E:** enter/exit the farmhouse from near its door. Walls remain solid;
  the roof is hidden when inside. The HUD shows current location and house
  temperature, separate from the outdoor weather.
- At the **wood stove**, select wood in the hotbar and press **E** to add one
  log. Refuel the same way while burning. The HUD shows the remaining burn time.
- The house HUD shows condition, insulation and the current relative heat
  transfer (Varmetap). Condition decreases gradually as time passes.
- **E** at the workbench to the right of the exterior house door: open the
  maintenance menu. Select repair or insulation upgrade with the displayed
  wood cost. Enter activates the focused button; E/Escape or walking away
  closes the panel. No specific hotbar selection is required.
- After harvesting or clearing dead/rotten crops, select the hoe and press E
  on the plot before sowing again. Moisture remains unchanged.
- **F5 / F9:** save/load, including survival stats, house state, remaining
  stove fuel and house quality. Versions 1–5 remain loadable; see [save-system.md](save-system.md).

## Balance and scope

These are fictional game-balance values, not a real-life physiological model.
They are deliberately centralized in `autoload/player_vitals.gd` for tuning.
The default satiety drain is 24 points per game day. Empty satiety and severe
cold/heat drain health; if well-fed and comfortable, a living player can
recover slowly. Rain and snowstorms increase exposure. Temperature moves
toward a weather-dependent target rather than jumping to it.

Food is data-driven through the ItemData resource: a food item must have
the FOOD type and a positive finite satiety_restore value. Potatoes restore
10 satiety points per item and carrots restore 6. These are provisional game
balance values. Both resources remain plantable because CropManager selects
crops by item ID. The selected stack is consumed first and emptied slots do
not shift. A full or nearly full player (less than one point missing) cannot
waste food. Any excess gain is capped at 100; food does not heal instantly.

Zero health produces a critical warning, but does not end the prototype or
lock movement. The player can eat, shelter indoors and heat the house, but
cannot yet recover from zero health; this allows testing farming and weather
without getting stuck.
Gameplay death/recovery should be designed only when usable survival
countermeasures exist. Test-time mode accelerates all consequences; use it
in short bursts or save first.

`PlayerVitals` listens to a dedicated minute-advanced event. Refreshing the
HUD or restoring a save does not advance the simulation. Food calls
`add_satiety()` only after consuming one item from the selected slot.

## Farmhouse and indoor climate

The first farmhouse is a placeholder cabin on the farm, with physical walls
and a door. The interior and exterior are two views of the same world rather
than separate scenes. Crops, time and weather continue while the player is
inside. The door uses the normal interaction radius; exit from its interior
side.

HouseClimate updates before PlayerVitals each in-game minute. The unheated
room starts at outdoor air temperature and approaches the current outdoor
temperature with a base 360-game-minute thermal response, modified by house
quality and weather. It blocks the extra
exposure penalty from wind and precipitation but does not produce heat on its own.
Stored warmth from a warmer day can help temporarily; after a prolonged
cold period the room will also get cold. This simple model is a foundation
for winter survival, not a final balance model.

## Wood stove

An original placeholder cast-iron stove sits in the rear-right interior.
Select wood (normally slot 7 at the start), approach the stove and press E.
One selected wood item is removed only when an entire new log fits. One log
adds 240 game minutes (4 hours), with a maximum of 960 minutes (16 hours).
No fuel is taken from other hotbar slots; empty, wrong-item or full-stove
interactions leave inventory unchanged. The first log lights the fire.
The orange firebox and HUD countdown switch off when the last minute burns.

The stove burns one minute's fuel per game minute, adding up to 0.15 °C of
heat per minute on top of normal thermal exchange. A simple draft/ventilation
model tapers the useful heat linearly from 22 °C to zero at 30 °C, so constant
firing cannot cause extreme indoor heat. Outdoor air can still heat the room
above 30 °C; the stove does not cool it artificially. Fuel keeps burning at
the same rate even when heat output is reduced. It burns while the player is
outdoors, and the room loses heat naturally once fuel runs out. There is no
manual extinguish action yet. These are provisional game values centralized
in HouseClimate. Test-time mode can burn through one log in
about 0.24 real seconds; switch to normal time when testing the countdown.
House quality now changes the rate of heat loss, so a well-insulated home
needs less firing to maintain the same warmth. Each log still burns for four
game hours; fuel consumption per burning minute does not change.

## House condition and insulation

The prototype starts with 75% structural condition and 60% insulation. The
condition wears continuously in game time (percentage points per in-game
day):

| Weather | Condition loss/day | Weather exposure |
|---|---:|---:|
| Clear / overcast | 0.05 | 0.00 |
| Rain | 0.35 | 0.15 |
| Snow | 0.20 | 0.10 |
| Storm | 1.00 | 0.70 |
| Blizzard | 1.40 | 1.00 |

Insulation is a separate 0–100 rating, which remains fixed unless upgraded
by the player. Damage increases leakage even when insulation materials are
unchanged. At zero condition the prototype cabin remains usable; collapse
and visible damage are still deferred.

The relative heat-transfer multiplier is the product of three factors:

- Condition: linearly 1.6 at 0% to 0.8 at 100%.
- Insulation: linearly 1.6 at 0% to 0.6 at 100%.
- Weather: 1 + exposure × (0.15 + 0.50 × missing condition fraction).

Each game minute, move the indoor air toward the outdoor air by the
multiplier divided by the base thermal response (clamped to at most 1),
then add the temperature-limited stove heat if fuel was present at the start
of that minute.
Apply that minute's weather wear to condition afterwards. The HUD displays
the current multiplier relative to the prior calm-weather baseline (×1.00).
A higher value means faster heat exchange, both winter heat loss and summer
heat gain. With full quality the calm multiplier is ×0.48; at zero quality
it is ×2.56, and in a blizzard can reach ×4.22. The stove itself continues
to burn at the same rate, though useful room heating tapers at warm
temperatures to prevent extreme stove-induced overheating.

Condition can reach zero but never become negative. Wear continues when
the player is outdoors or the stove is off. Weather-change and HUD refresh
signals only recalculate display data; they do not age the house. Values and
formula are provisional game balance in HouseClimate.

## House repairs and insulation upgrades

A small workbench to the right of the outside door is the maintenance interaction
point. Approach and press E. The menu shows current condition, insulation,
wood available and the cost of each option. Choose with mouse or keyboard.
The clock continues to run; walking away closes the menu. It cannot be
opened through the wall or used remotely.

| Action | Full gain | Full cost |
|---|---:|---:|
| Repair | 15 condition percentage points | 3 wood |
| Insulation upgrade | 10 insulation percentage points | 5 wood |

The final smaller gain is priced proportionally to the displayed gain,
rounded up to a whole wood item. A repair requires at least 1 percentage
point of missing condition so minute-by-minute tiny wear does not waste wood.
At maximum insulation no upgrade is offered. Unaffordable actions are
disabled and always revalidated at purchase. Costs use all wood stacks,
with the selected wood stack first if relevant; no other item is consumed.
Successful repairs do not increase insulation and successful upgrades do not
repair the building. Neither action heats the room or replenishes the stove.
The existing wood resource is temporarily used for both fuel and building
materials; later material types and visual building upgrades can be added.
No other tools or materials are required in this prototype.

## Replanting the farm

Each normal or overripe harvest, failed zero-yield harvest, or clearing a
dead/rotten crop returns the plot to UNTILLED and restores the unprepared
visual. The player must select the hoe and use E again before planting a new
crop. Attempts to sow before tilling cannot spend a seed. Soil moisture and
weather history are preserved, and other plots are unaffected. A growing crop
that is not yet ready for harvest does not reset soil.

## Validation

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/player_vitals_test.tscn
godot --headless --path . res://tests/food_consumption_test.tscn
godot --headless --path . res://tests/house_test.tscn
godot --headless --path . res://tests/stove_test.tscn
godot --headless --path . res://tests/house_insulation_test.tscn
godot --headless --path . res://tests/gameplay_fixes_test.tscn
godot --headless --path . res://tests/house_maintenance_test.tscn
godot --headless --path . res://tests/save_system_test.tscn
godot --headless --path . res://tests/smoke_test.tscn
```

Manual test: open the farm, verify the new HUD, toggle T, watch satiety and
temperature over time, and return to normal speed. Select a potato or carrot
and press F while hungry; check both the quantity and satiety. Try a tool and
a full satiety bar to check rejection, try planting with E, then save and
load to verify both values return. A previous version 1 save should load with all old progress
intact and full new survival stats. Re-save it to upgrade the format.

Walk up to the house door and press E. Confirm the roof disappears, the HUD
shows Inne, and solid walls prevent walking out except through the door.
Compare outdoor and indoor temperatures during a weather change; use T
briefly. Save inside and load after a restart, then exit with E.

At the stove, try E with a tool, then select wood and press E. Check that
exactly one wood is removed per successful interaction, the firebox lights,
the house temperature rises in cold weather, and the HUD counts down. Fill
the stove and try adding more; no wood should be lost if there is no room.
Go outside, make sure fuel still burns, save and reload. Let the fire burn
out and confirm that the room gradually cools. Use normal time to observe the
countdown, since test time is extremely fast.

Start a new farm and verify condition 75.0% and insulation 60.0%. Save first,
then use T for a few game days and watch condition decline. Insulation remains
unchanged. Compare calm weather with rain and storms: Varmetap should rise
in rough weather. Return to normal time, light the stove and observe the
indoor temperature. F5/F9 restores quality and fuel exactly. The automated
insulation test also compares good and leaky houses with identical fuel and
weather and verifies all weather wear rates.

Approach the maintenance workbench on the right side of the front door,
open it with E, repair and upgrade. Verify the indicated wood count and
quality update, and the heat-loss multiplier decreases. Try with insufficient
wood and at maximum quality. Save/reload, then check that the purchases and
remaining wood persist. Close with E/Esc or walk away. The gameplay fixes
test verifies continuous firing remains bounded and that repeat planting
requires another hoe pass, including after saving and loading.

## Food storage and shelf life

Enter the farmhouse and approach the floor hatch on the left, marked
"E: Matlager". Press E. Select food in the hotbar with 1–0, deposit one or
the selected stack, and withdraw one or all of a food type. Space is shared
across types (120 food units). A partial transfer leaves any remainder where
it was. The menu closes when leaving reach or pressing E/Esc.

Initial gameplay balance (not real-world shelf-life advice):

| Food | Carried | Cool cellar |
| --- | --- | --- |
| Potato | 14 game days | 56 game days |
| Carrot | 7 game days | 28 game days |
| Dried potato | up to 60 game days | up to 240 game days |
| Dried carrot | up to 45 game days | up to 180 game days |

Food on the ground ages at the carried rate, twice as fast when outdoor
temperature exceeds 20 °C. The cool cellar uses a constant quarter-rate
independent of the stove; this represents a separate underground space, not
a simulated room. Each game minute reduces remaining freshness. Newly
harvested food is fresh; stacking it with older food preserves each batch's
age. Consumption and transfers take the oldest part of the selected stack
first; the hotbar tooltip and cellar label show the oldest lot's projected
remaining days, rounded up. Spoiled food is removed automatically and is
unavailable to eat or plant. Inventory and cellar losses give HUD feedback;
ground losses simply disappear. No offline aging, cooking, rotten-food items or temperature simulation
inside the cellar yet.

For testing, save first, then briefly use T to advance time rapidly. Test
transfers, mixture of old and fresh food, full inventory, spoilage, and F5/F9.
Return to normal time before continuing the game.

## Drying food for winter

Light the house stove (select wood and press E at the stove). Approach the
drying rack between the cellar hatch and stove; press E. Choose raw potatoes
or carrots in the hotbar and click "Tørk 1" or "Tørk opptil 10". One batch
takes 120 **heated** game minutes and uses the existing stove fuel; no
additional wood is consumed beyond normal burning. The last burning minute
counts. If the stove goes out, drying pauses and resumes on relighting.
The process continues while the player is outside. A full stove does not
speed up drying.

One raw item makes one dried item. The recipe keeps the fraction of remaining
freshness (after the last processing minute), rounded down to whole freshness
units, and multiplies by the dried item's larger shelf-life budget. It never
starts old food at 100% freshness. Raw food ages at its normal carried rate
while on the rack, even when paused; only still-fresh lots finish. Finished
food also ages until collected. Raw food can be returned at any time; a
partial collection leaves the rest of the batch on the rack with its progress.
A full inventory leaves the rack unchanged. The dried foods are separate
items, marked T in the hotbar and tinted, edible with F (8 satiety for dried
potato, 5 for dried carrot) but not plantable. Store them in the cellar to
extend shelf life further. This is a simplified gameplay model, not actual
food processing guidance; salting, smoking, cooking and specialized
ingredients are deferred until additional food sources exist.

## Sleep, rest and energy

The bed is on the left side of the farmhouse, near the front. Enter the
house, stand near the bed and press E. Choose one hour of rest, eight hours
of sleep or sleep until 06:00 (available between 18:00 and 06:00, up to
twelve hours). The clock accelerates through every game minute. The player
cannot move, interact or eat while asleep/resting. E/Esc or the abort button
wakes the player without skipping the remaining minutes; the previous test
or normal speed returns. The bed displays a sleep indicator, not a lying
character animation. Full energy does not block rest; it can pass time.

Initial gameplay balancing:
- Awake: lose 5 energy per game hour.
- Rest: regain 8 energy per game hour; sleep: 12.5 energy per hour, up to 100.
- Successful axe hits cost 1.5 energy, tilling costs 2, effective watering
  and planting cost 0.5 each, clearing costs 0.5, harvesting 1, and house
  repair/insulation costs 0.6 per wood used. Failed and no-op actions do not
  spend energy. Ordinary walking uses the regular awake time cost.
- Below 25 energy, walk speed falls linearly to 55% at zero. A zero-energy
  player can still act; no extra health damage or collapse is added yet.
- A cold/overheated house or unsafe body temperature halves recovery;
  below 25 satiety halves it again, so both together give 25% recovery.
  Game-specific critical health, starvation or severe body temperature
  interrupts rest and prevents starting another session until safe.
  Normal health/satiety/temperature simulation still runs.

Weather and crop growth advance on calendar boundaries; stove burns,
food ages and drying proceeds during the entire rest period. There is no
automatic refill, invulnerability or healing bonus. Energy and active
session progress are persistent (save version 9); older saves start fully
rested and awake. Manual tests: try a warm and a cold rest, walk with low
energy, sleep across midnight, abort, and F5/F9 during sleep. This is a
fictional gameplay model and the values need balancing for the first winter.

## Death and recovery

Reaching zero health from starvation, cold or overheating ends the current
run. The death screen shows the damage cause(s) and calendar time. Game time
stops at the lethal minute: weather, crops, stove fuel, food aging and rest
stop progressing. Movement, interactions, food consumption and test-time
acceleration are disabled. Active sleep is cancelled.

Choose "Last siste lagring" (or press F9) to restore the last living save;
a missing or corrupt primary can fall back to the valid backup. A failed
load leaves the player dead and the death menu open. F5 cannot overwrite a
living save after death. If no save exists, the load button is disabled.
Choose "Start ny gård" and confirm to reset the entire farm, starting
inventory, calendar and survival systems. The existing save and backup are
not deleted or overwritten by restarting; save explicitly to replace
the current slot. There is no automatic save or permanent save deletion.
Unsaved progress is lost on recovery/restart.

Manual test: F5 while healthy, then advance time with T without food. Verify
the clock stops, F5 is blocked, and the death screen shows the reason and
date. Recover using its load button, then repeat and confirm a fresh start.
For older pre-death saves at zero health, see [save-system.md](save-system.md).

## Preparing for the first winter

The farm now has a woodland access point (Vedskog) below the original trees
on the left side of the farm. Walk up to it, select the axe and press E.
Each successful interaction gathers up to two wood, uses 1.5 energy and
counts toward eight wood per game day (four in storms) outside winter.
In winter the limit is four, or two in a snowstorm. Skilled forestry
can increase each action's yield but does not increase the daily limit.
Only wood that fits in the backpack is deducted. The quota refreshes
with the day and is preserved in version 11 and later saves; save/load, full bags
and death cannot be used to generate extra wood. This represents access
to nearby woodland, not trees growing back overnight. The original two
trees still work as before and do not regrow.

The shovel now drains tilled soil: select it and press E next to a plot.
One action reduces moisture by up to 20 points, to a lower limit of 65%,
and consumes one energy. Below that limit the action has no effect or
cost. The next daily weather update still governs crop stress; drainage
does not undo damage or reset stress immediately. Use a crop item or
other non-working slot to harvest, not the shovel.

The HUD shows days until winter (or days remaining during winter), food
reserves expressed as estimated whole-game-day consumption and continuous
stove-burning time based on carried wood and remaining fuel. The food
estimate includes carried, cellar and chest food, but not food on the ground
or drying rack, seed requirements or the current satiety bar. A separate
estimate, "Mat etter svinn", uses the individual food lots, respective
storage decay and earliest-expiring-first consumption from the current time.
Storing food in the cellar changes usable days only when it prevents
projected spoilage. The tooltip explains projected loss, while the cellar
menu previews the oldest lot’s remaining shelf life carried versus stored.
The menu is bounded to the viewport with a scrollable list of occupied rows.
The separate "Mat ved vinterstart" forecast counts current food lots
that will still be edible at the first minute of winter if none is eaten
or moved beforehand. It excludes further spoilage during winter and
displays a dash once winter is underway.
It is an estimate, not a guarantee; it does not simulate individual meals
or future transfers. Autumn and winter display a wood stockpile target
of three logs per remaining winter day (84 at the default autumn start).
The fuel estimate includes chests but excludes repair/insulation costs. Entering spring in
year 2 shows "Første vinter overlevd!" for that day. This is a milestone
indicator, not a separate win screen; gameplay continues.

At the default 28-day seasons the last 8 days of autumn are risky for
sowing potatoes. Winter requires 672 satiety points over the full season
and up to 168 wood for continuous heating. Store food in the cellar,
use drying to extend shelf life, keep seed potatoes for next spring,
repair/insulate the house, and build a wood reserve in a crafted chest
for winter, when gathering cannot sustain continuous heating alone. These
are game-balance figures only. No crop maturation, weather, satiety or stove coefficients were changed in
package 9; woodland access is scarcer in winter.

Verification: `tests/first_winter_test.tscn` simulates a full year using
the actual minute/day signals, crop, food storage and preservation
transactions, stove, sleep, repair/upgrade, building a chest and gathering/
storing wood. It models
one hour outside for daily work and places the player near relevant
stations rather than simulating walking. The nine deterministic package-9 runs use seeds 1–5, 42, 100, 999 and 2026.
See [year-balance.md](year-balance.md) for the comparison.
`tests/woodlot_test.tscn` checks the controls, save compatibility,
drainage, and lethal winter neglect. These scenarios are not a proof
that every random weather year is survivable or that the manual game
difficulty is final.

## The village

The village is a separate editable scene, `scenes/world/village.tscn`,
instanced alongside the farm under the persistent world root. The fixed
camera shows only the active map, movement is bounded to that map, and
the same player and HUD are reused. A clearly marked E sign below the
farm plots takes the player to the village; a sign on the village's west
path returns to the farm. The arrival markers are beyond immediate gate
reach, so a single interaction cannot bounce between locations. Travel
is blocked when indoors, resting or dead.

The village has a timber general store, smithy, community house and well.
For now, buildings are solid scenery, not enterable, and there are no
NPCs or available trades yet. Travel is instantaneous with no extra
travel-time charge; regular game minutes, outdoor exposure, food aging,
stove burning, drying, crop growth and woodland quota updates continue.
House repairs, shelter and rest are still available only at the farm.
F5/F9, death and recovery work in either area. The art uses the original
prototype polygon style and the existing tree asset. Seasonal village
art, additional routes, interiors and NPC interactions are later work.

## Next priorities

Eating selected food, nutrition, farmhouse shelter, wood heating, weather
wear/heat transfer, and paid house repairs and insulation upgrades are now
implemented. Replanting requires tilling again. Food storage, per-lot spoilage and drying now support preparation for winter.
Sleep, rest and exhaustion add a daily rhythm. Death and save recovery now
make survival failure consequential.

1. NPC identities, names, village placement and schedules.
2. Conversations, trading and relationships.
3. Village winter survival, shared supplies and consequences.
4. Further balance from manual playtesting of the first winter.


## Acquiring storage and preservation

A new farmhouse starts with a bed and wood stove, but no cellar or drying
rack. Gather wood and visit the village landhandler during working hours.
Choose **Byttehandel** or **Utstyr** and exchange 24 wood for the cellar or 16 wood for the
drying rack. Installations are automatically installed at their existing
house locations, do not occupy inventory space, and cannot be purchased
again. Until installed, the objects are invisible and cannot be interacted
with or used. Existing saves retain installations from the versions that
originally introduced them. See [village-social.md](village-social.md).


## Construction and crafting

Use B or the HUD's Build / craft button while outdoors on the farm. Build a
workbench from eight wood, interact with E nearby, and use the crafting recipe
to convert wood to planks. With planks you can place fences, working gates and
additional fields. The built fields follow the same tilling, planting, weather,
growth, harvest and clearing mechanics as the starter fields. Build and craft
actions use energy and paid materials; demolishing refunds only part of the
cost. House installations remain village purchases. [Construction guide](construction.md).

## Wilderness food

Travel through the sign beside the farm's woodlot to the separate
wilderness map. Harvest berries in summer/autumn, catch fish with a
crafted fishing rod, or gather game with crafted hunting gear. Opportunities
are limited by the weather, season, energy, carrying capacity and daily
quotas. Each successful trip advances game time. Fish and game must
be cooked on a burning stove or prepared on the purchased drying rack
before eating; berries can be eaten directly. See [wilderness.md](wilderness.md).

## Livestock and winter preparation

Build a hen house or 2 × 2 sheep barn, order animals through the
landhandler's **Dyr og fôr** tab, and grow oats or gather hay.
Individual animal health, feed, water, cold protection and product
progress are saved. Insulating and stocking housing before winter
makes caring for the animals possible through the full season.
Uncollected eggs spoil, wool can be bartered, and neglect can cause
animal deaths. [Livestock guide](livestock.md).
