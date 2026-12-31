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
- **F5 / F9:** save/load, including all three stats and house state. Version
  1 and 2 saves remain loadable; see [save-system.md](save-system.md).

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
lock movement. The player can eat and shelter indoors, but cannot yet heat
the house or recover
from zero health; this allows testing farming and weather without getting stuck.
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
temperature with a 360-game-minute thermal response. It blocks the extra
exposure penalty from wind and precipitation but does not produce heat.
Stored warmth from a warmer day can help temporarily; after a prolonged
cold period the room will also get cold. This simple model is a foundation
for heating and insulation, not a final balance model.

## Validation

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/player_vitals_test.tscn
godot --headless --path . res://tests/food_consumption_test.tscn
godot --headless --path . res://tests/house_test.tscn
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

## Next priorities

Eating selected food, nutrition and the first farmhouse shelter are now implemented.

1. Stove/fireplace, fuel storage, heating and wood consumption.
2. House condition, insulation and weather-dependent heat loss.
3. Repair and upgrade system with material costs.
4. Food storage, spoilage and preservation for winter.
5. Sleep/rest and survival failure/recovery flow.
6. First playable winter: balance resources, weather, food and fuel.
7. Small village, relationships, trade and support for NPCs after the farm
   survival loop is stable.
