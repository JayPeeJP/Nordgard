# Save system (version 1)

## Playing

Start the farm normally. While the game window is focused:

- **F5:** save to the local save slot.
- **F9:** load the last save.
- Save before closing the game. Starting Nordgard always starts a fresh farm;
  press F9 to continue. No automatic overwrite or autosave is enabled yet.

The HUD confirms success or reports a problem. Saved state includes the player
position, calendar, current and target temperature, remaining weather-period
days, all ten inventory slots, selection, soil moisture and tilling, crop age,
health, growth stage and stress, remaining trees and their health, and items on
the ground (including their quantities). Loading does not consume seeds, age
crops or recreate harvested trees and collected items.

The single-slot JSON file lives at `user://nordgard_save.json`, in Godot's user
data directory, outside the Git repository. Godot's Project > Open User Data
Folder can locate this directory. A subsequent successful save retains the
previous file as `nordgard_save.json.bak`. The loader tries this backup if the
primary is missing or damaged; it never silently loads an unsupported version.
If no valid save can be loaded, the current game is unchanged.

## Scope and compatibility

Version 1 supports the current farm scene. Static plots and trees use their
scene node names for identification; renaming plots or changing their number
requires a save migration, or a new save. As the world expands, add persistent
object IDs, additional scene registries and migrations. Future survival
systems must add their fields to the save data. The calendar and weather state
are saved, but future random weather draws are not guaranteed to be identical.
The real-time clock speed remains a project test setting, not a saved value.

## Verification

From the project root:

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/smoke_test.tscn
godot --headless --path . res://tests/save_system_test.tscn
```

To exercise both real keyboard shortcuts in two independent Godot processes
on Linux, isolate the user data directory so the test cannot touch your save:

```sh
test_data=$(mktemp -d)
XDG_DATA_HOME="$test_data" godot --headless --path . res://tests/save_system_test.tscn -- --restart-write
XDG_DATA_HOME="$test_data" godot --headless --path . res://tests/save_system_test.tscn -- --restart-read
rm -rf "$test_data"
```

Manual Windows test: start the game, plant a crop, change a tool, collect a
ground item, chop a tree, move the player and press F5. Stop the game, start
it again and press F9. Check that the position, inventory, existing crops,
trees and dropped items match the saved state. The current prototype uses a
very fast test clock; time will start running again immediately after loading.
