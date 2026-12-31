# Player survival — prototype

## Controls and HUD

- Health: 0–100. Cold, overheating and starvation gradually cause damage.
- Satiety: 100 is full, 0 is empty; decreases with in-game minutes.
- Body temperature: starts at 37.0 °C. Changes gradually according to outdoor
  temperature and exposure to weather.
- Warnings appear for low health, hunger, cold and heat. The HUD is separate
  from the existing hotbar.
- **T:** toggle rapid test time. Normal time defaults to 0.25 real seconds
  per in-game minute (~6 real minutes per full game day). Rapid test time
  uses the old 0.001 interval (~1.44 real seconds per full game day).
  Both run the same survival and weather simulation.
- **F5 / F9:** save/load, including all three stats. Version 1 saves remain
  loadable and initialize the new stats to their defaults.

## Balance and scope

These are fictional game-balance values, not a real-life physiological model.
They are deliberately centralized in `autoload/player_vitals.gd` for tuning.
The default satiety drain is 24 points per game day. Empty satiety and severe
cold/heat drain health; if well-fed and comfortable, a living player can
recover slowly. Rain and snowstorms increase exposure. Temperature moves
toward a weather-dependent target rather than jumping to it.

Zero health produces a critical warning, but does not end the prototype or
lock movement. The player cannot yet eat, heat a house or recover from zero
health; this allows testing farming and weather without getting stuck.
Gameplay death/recovery should be designed only when usable survival
countermeasures exist. Test-time mode accelerates all consequences; use it
in short bursts or save first.

`PlayerVitals` listens to a dedicated minute-advanced event. Refreshing the
HUD or restoring a save does not advance the simulation. Food can later call
`add_satiety()` after consuming an inventory item. Indoor temperatures can later
replace the outdoor effective temperature input.

## Validation

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/player_vitals_test.tscn
godot --headless --path . res://tests/save_system_test.tscn
godot --headless --path . res://tests/smoke_test.tscn
```

Manual test: open the farm, verify the new HUD, toggle T, watch satiety and
temperature over time, and return to normal speed. Save and load to verify
the values return. A previous version 1 save should load with all old progress
intact and full new survival stats. Re-save it to upgrade the format.

## Next priorities

1. Eating food from the selected inventory slot; define nutrition, validate
   consumption, update satiety and persist inventory.
2. House, interior/exterior transition and indoor temperature.
3. Stove/fireplace, fuel storage, heating and wood consumption.
4. House condition, insulation and weather-dependent heat loss.
5. Repair and upgrade system with material costs.
6. Food storage, spoilage and preservation for winter.
7. Sleep/rest and survival failure/recovery flow.
8. First playable winter: balance resources, weather, food and fuel.
9. Small village, relationships, trade and support for NPCs after the farm
   survival loop is stable.
