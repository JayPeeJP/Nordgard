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
- **F5 / F9:** save/load, including survival stats, house state, remaining
  stove fuel and house quality. Versions 1–4 remain loadable; see [save-system.md](save-system.md).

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

The stove burns one minute's fuel per game minute and adds 0.15 °C of heat
per minute on top of normal thermal exchange. The room warms gradually.
It keeps burning while the player is outdoors, and loses heat naturally
once fuel runs out. There is no automatic thermostat or extinguish action
yet; avoid excessive firing on warm days. These are provisional game values
centralized in HouseClimate. Test-time mode can burn through one log in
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

Insulation is a separate 0–100 rating, which remains fixed until future
upgrades. Damage increases leakage even when insulation materials are unchanged.
At zero condition the prototype cabin remains usable; collapse, visible damage,
repair materials and upgrades are deferred. There is no free repair input.

The relative heat-transfer multiplier is the product of three factors:

- Condition: linearly 1.6 at 0% to 0.8 at 100%.
- Insulation: linearly 1.6 at 0% to 0.6 at 100%.
- Weather: 1 + exposure × (0.15 + 0.50 × missing condition fraction).

Each game minute, move the indoor air toward the outdoor air by the
multiplier divided by the base thermal response (clamped to at most 1),
then add the stove heat if fuel was present at the start of that minute.
Apply that minute's weather wear to condition afterwards. The HUD displays
the current multiplier relative to the prior calm-weather baseline (×1.00).
A higher value means faster heat exchange, both winter heat loss and summer
heat gain. With full quality the calm multiplier is ×0.48; at zero quality
it is ×2.56, and in a blizzard can reach ×4.22. The stove itself continues
to burn at the same rate, with the possibility of overheating a well-insulated
house if fueled for too long.

Condition can reach zero but never become negative. Wear continues when
the player is outdoors or the stove is off. Weather-change and HUD refresh
signals only recalculate display data; they do not age the house. Values and
formula are provisional game balance in HouseClimate. Bounded setters are
ready for the next material-cost repair/upgrade system.

## Validation

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/player_vitals_test.tscn
godot --headless --path . res://tests/food_consumption_test.tscn
godot --headless --path . res://tests/house_test.tscn
godot --headless --path . res://tests/stove_test.tscn
godot --headless --path . res://tests/house_insulation_test.tscn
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
weather and verifies all weather wear rates. Repair/upgrade actions will arrive
in the next milestone.

## Next priorities

Eating selected food, nutrition, farmhouse shelter, wood heating, condition,
insulation and weather-dependent heat transfer are now implemented.

1. Repair and upgrade system with material costs.
2. Food storage, spoilage and preservation for winter.
3. Sleep/rest and survival failure/recovery flow.
4. First playable winter: balance resources, weather, food and fuel.
5. Small village, relationships, trade and support for NPCs after the farm
   survival loop is stable.
