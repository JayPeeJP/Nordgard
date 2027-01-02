# Save system (version 21)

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
the ground (including their quantities), plus the player's health, satiety
and body temperature, indoor house temperature and whether the player is
inside, the remaining burn time in the wood stove, house condition and
insulation, food freshness lots in inventory and world drops, and the cellar
inventory, plus raw or dried food and accumulated heated minutes on the
drying rack, plus player energy and active rest/sleep progress. Loading does not consume seeds or fuel, age crops or the house,
advance the survival simulation, or recreate harvested trees and collected
items.

The single-slot JSON file lives at `user://nordgard_save.json`, in Godot's user
data directory, outside the Git repository. Godot's Project > Open User Data
Folder can locate this directory. A subsequent successful save retains the
previous file as `nordgard_save.json.bak`. The loader tries this backup if the
primary is missing or damaged; it never silently loads an unsupported version.
If no valid save can be loaded, the current game is unchanged. After death, F5
is blocked and F9 (or the death menu) can recover the last valid save. Starting
a new farm from the death menu requires confirmation and leaves both existing
save files unchanged until the player explicitly saves again.

## Scope and compatibility

Package 9 changes winter gathering quotas and derives food/wood planning
estimates from existing save state. The format remains version 21. Older
winter saves may already have gathered up to eight wood; validation keeps
the original absolute limit of eight and prevents any further gathering
if the new daily limit has been reached. No stock, XP or progress is lost.


Version 21 persists all seven cumulative skill XP totals in the `skills` dictionary.
Only integer XP from 0 to 1180 for exactly the seven registered skill IDs is
accepted. Levels and bonuses are derived, never stored separately. Versions
1–20 start skills at level 1 and keep all previously saved progress. A new
farm resets skills. See [skills.md](skills.md).

Version 20 persists the player skilling wallet, individual village purses,
last weekly outside-market day and expanded real village goods. Version 19
and earlier saves retain their existing items, chests, livestock and social
state; the new currency ledger initializes. See [economy.md](economy.md).

Version 19 persists each built chest and its 16 independent item slots,
including exact freshness batches and empty positions. Version 18 saves
remain valid without receiving free storage. See [storage.md](storage.md).

Version 18 adds livestock state to each coop and barn entry in
`construction`. Each animal has a unique building-local ID, health,
satiety, hydration and production progress. The entry persists feed and
water reserves, insulation, total losses, the last simulated day and
uncollected products with exact freshness lots. The barn's 2 × 2 footprint
is validated for overlap across all four tiles. The `livestock_market`
object stores daily order usage; the wilderness state now includes
`hay` in addition to the three original sites. Village wool stock uses the
existing stock schema. Version 17 and earlier initialize the new
market/hay quotas without granting animals or new structures. Existing
equipment ownership, construction, crops and previous supplies are kept.
See [livestock.md](livestock.md).


Version 17 adds the wilderness map ID and a `wilderness` object keyed
by `berries`, `fish` and `hunt`. Each record stores the current total
day and attempts used (or zero for an unused/expired quota). Loading
cannot reset the current day's work or revive another day's quota.
Versions 1–16 load with fresh wilderness quotas and all previous
structures and installations intact. The farm entrance occupies part of
the pre-existing woodlot reservation, so migration does not invalidate
previously placed structures. The new catches, tools and prepared food
use the same inventory, food lot, cellar and drying-rack schemas.
See [wilderness.md](wilderness.md).

Version 16 persists construction in a `construction` array. Every entry
has a unique 48-pixel grid coordinate, registered kind, orientation and gate
open flag. Built farm plots also store the full existing soil/crop state,
including stress and freshness-related growth state. Validation rejects
duplicate or reserved cells, out-of-bounds sites, impossible rotations and gate
states, malformed crops, and solid constructions overlapping the saved player.
A version 15 save has no player-built structures; its explicit house equipment
ownership is preserved exactly. Versions 1–14 follow their original migration
rules. The placement preview and open build menu are session-only. A new game
resets construction. See [construction.md](construction.md).


Version 15 stores the two purchased house installations in
`house_equipment` (boolean keys `cellar` and `drying_rack`).
New games start without either, and the bed and stove are always installed.
A locked installation may not contain food. Loading versions 7–14 keeps the
previously free cellar, and loading versions 8–14 keeps the previously free
drying rack, even if they were empty. Versions 1–6 have neither installation; version 7 only has the cellar. Version 14
resident life data and all existing inventory, age, rack progress, and stock
are preserved. Repeated purchases are rejected, and a newly purchased
installation is immediately usable upon returning to the farm.

Version 14 adds the `village_life` ledger, independent of v13 trade stock
and trust. It records each resident's health, hunger, body and home
temperature, illness, remaining fuel hours, last work day, death day/cause,
and the two accepted help requests with progress and resolution/completion days.
A dead resident cannot have active requests or fuel; invalid health,
temperatures, progress, and dates are rejected. Version 13 keeps its exact
social ledger and location while initializing only the new resident life data.
Versions 1–12 initialize both resident ledgers. Loading never ticks time or
grants extra food to an existing v13 stock. Death remains permanent within
the saved timeline; a new game or earlier save can restore residents.

Version 13 adds the `village_social` ledger keyed by the three stable resident IDs.
It stores trust (0–100), last total-day markers for dialogue choices, gifts and
trades (0 for never), and finite NPC stock with exact food batch freshness.
Unknown/missing residents, invalid quotas, stock above the per-item cap, and
invalid food batches are rejected before the scene changes. Versions 1–12
initialize resident trust and stocks without changing player goods or location.
An open conversation is session-only and closes on load/new game.

Version 12 stores the active location ID ("farm" or "village") and the
player's position in that map's local coordinates. Both maps belong to
one persistent farm-world scene; the same farm and survival state is saved
from either location. A village save cannot claim farmhouse shelter or
an active bed session. Unknown location IDs and out-of-bounds current
positions are rejected before changing scenes. Versions 1–11 start on
the farm at their original saved position; older saves outside the newly
bounded map return to the original safe farm spawn. The prior quota
and all existing progress are retained.

Version 11 adds the woodland daily gathering quota. Versions 1–10 load with
a new, unused woodland access point; no existing trees, items or wood are
restored or granted. The quota records the current total day and collected
wood (0–8), or zero day/zero collected for an unused or expired quota. Invalid
quota data is rejected before replacing the farm. The next day replenishes
the allowance; the limit is four during storms and snowstorms.
Versions 10–16 require living player health (> 0). Death is a session state,
not a saved game. Versions 2–9 with zero health (allowed before death was
implemented) load with 25 health and all other progress preserved; the next
successful F5 upgrades the file and enforces the new rule.
Version 9 stores energy and sleep/rest sessions. Version 8 stores the drying
rack. Version 7 stores freshness and the food
cellar. Version 6 introduced bounded stove heating, repeat tilling and paid
house maintenance. Versions 1–15 still load.
Version 1 initializes health and satiety at 100% and body temperature at
37.0 °C; version 2 preserves all existing vitals. Both start with an unheated
house at the saved outdoor temperature and the player outside. If an old
saved position overlaps the new house footprint, the player starts by the
door instead. Version 3 preserves the house temperature and indoor/outdoor
position, except that an indoor position overlapping the new stove is moved
to the safe inside doorway marker. Versions 1–3 start with an empty stove:
no firewood is added or removed. Version 4 preserves saved fuel, temperature
and indoor/outdoor position. Versions 1–4 introduce the default house
condition (75%) and insulation (60%); version 5 preserves existing quality.
For older saves, normalize unrealistic previous stove overheating once: the
restored indoor temperature is at most the greater of 30 °C and the saved
outdoor temperature. Versions 6–16 keep legitimate high ambient temperatures.
Repaired/upgrade quality and spent wood are already stored in the house and
inventory dictionaries; the open maintenance menu is not persistent.
Versions 1–6 had no shelf-life history: existing food starts fresh and the
cellar is not installed. The food storage menu is not saved.
Version 7 preserves existing food freshness and cellar contents exactly, with
the drying rack not yet installed. The drying menu is not persistent.
Versions 1–8 start with 100 energy and no active rest session. All older
fields are retained according to their original supported version.
F5 upgrades the save to version 18 and keeps the previous valid file as a
backup. Static plots and trees use their
scene node names for identification; renaming plots or changing their number
requires a save migration, or a new save. Player-built objects instead have their own stable grid identity and registry. Future survival
systems must add their fields to the save data. The calendar and weather state
are saved, but future random weather draws are not guaranteed to be identical.
The real-time clock speed and T-key test-time mode are session settings, not
saved values. See [survival.md](survival.md).

## Verification

From the project root:

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . res://tests/smoke_test.tscn
godot --headless --path . res://tests/save_system_test.tscn
godot --headless --path . res://tests/house_test.tscn
godot --headless --path . res://tests/house_equipment_test.tscn
godot --headless --path . res://tests/construction_test.tscn
godot --headless --path . res://tests/stove_test.tscn
godot --headless --path . res://tests/house_insulation_test.tscn
godot --headless --path . res://tests/gameplay_fixes_test.tscn
godot --headless --path . res://tests/house_maintenance_test.tscn
godot --headless --path . res://tests/food_storage_test.tscn
godot --headless --path . res://tests/food_preservation_test.tscn
godot --headless --path . res://tests/player_rest_test.tscn
godot --headless --path . res://tests/survival_failure_test.tscn
godot --headless --path . res://tests/woodlot_test.tscn
godot --headless --path . res://tests/village_travel_test.tscn
godot --headless --path . res://tests/first_winter_test.tscn -- --seed=2026
```

To exercise both real keyboard shortcuts in two independent Godot processes
on Linux, isolate the user data directory so the test cannot touch your save:

```sh
test_data=$(mktemp -d)
XDG_DATA_HOME="$test_data" godot --headless --path . res://tests/save_system_test.tscn -- --restart-write
XDG_DATA_HOME="$test_data" godot --headless --path . res://tests/save_system_test.tscn -- --restart-read
rm -rf "$test_data"
```

For the death screen, recovery buttons, and actual F5/F9 events, run with a
fresh isolated data directory:

```sh
test_data=$(mktemp -d)
XDG_DATA_HOME="$test_data" NORDGARD_DEATH_TEST_ISOLATED=1 godot --headless --path . res://tests/survival_failure_test.tscn
rm -rf "$test_data"
```

Manual Windows test: start the game, plant a crop, change a tool, collect a
ground item, chop a tree, move the player and press F5. Stop the game, start
it again and press F9. Check that the position, inventory, existing crops,
trees, dropped items and vitals match the saved state. Time starts running
again immediately after loading; T toggles rapid test time if needed.

Also enter the farmhouse with E, walk away from the door inside, save and
restart. F9 should restore the interior view, player position and indoor
temperature. Exit with E, save outside and repeat.

Fuel is stored as an integer number of remaining game minutes (0–960).
A save made while the stove is burning restores the exact remaining time
and room temperature. Loading or refreshing the HUD does not consume fuel.
The stove continues burning as game time advances, whether inside or outside;
there is no real-world offline consumption while the game is closed.

House condition and insulation are finite numbers within 0–100. Versions
5–12 require both values. Heat transfer and the HUD multiplier are derived from
these saved values and current weather; no extra derived state is stored.
Wear occurs only while the game clock advances, not on weather refresh, save
load, or while the game is closed.

After harvesting or clearing a dead/rotten crop, its empty plot is unprepared
and must be tilled again. Version 6 persists this through the existing soil
state. Old empty tilled plots remain tilled because older saves do not
distinguish freshly prepared plots from previously harvested plots.

## Food freshness

Versions 7–14 require a `food_batches` array for each nonempty hotbar slot,
stored food and world drop. Non-perishable items use an empty array;
perishable items store positive quantities and remaining integer freshness
units per lot. Their quantities must sum exactly to the parent amount.
The `food_storage` dictionary contains up to 120 food items across all
types. The loader validates them before replacing the farm.

Freshness changes only on elapsed game minutes. Saving, loading, visiting
the cellar, or closing the game does not age or refresh any food. Move
part of an older stack into the cellar, save and load, withdraw it, and
check that the exact remaining freshness follows the food. F5 preserves
the previous version in the regular backup when upgrading.

## Drying rack

Versions 8–14 require a `food_preservation` dictionary containing
`contents` (null or a valid food slot of 1–10 units) and `heated_minutes`
(0–120). Empty rack requires zero progress; raw food requires less than
120 heated minutes and a supported raw ingredient; ready output requires
120 and a registered dried product. Lot sums and freshness bounds are
validated just like inventory and cellar lots. Version 7 ignores this field
and starts the rack empty, without refreshing any existing food.
Loading never spends fuel or advances drying. Save during a paused batch,
load, relight the stove and verify progress resumes; save and reload the
finished food as well.

## Sleep, rest and energy

Versions 9–14 require a `rest` dictionary: finite energy (0–100), mode
(0 awake, 1 resting, 2 sleeping), total and remaining session minutes.
An awake player has both minute fields zero. A rest session is 60 minutes;
a sleep session is up to 720 minutes. Both require positive remaining time,
remaining time no larger than duration, and a player inside the farmhouse
within reach of the bed with non-critical survival stats. Invalid values
are rejected before changing the farm.

An active saved session restores the exact elapsed time, energy, food
freshness, stove fuel and drying progression. It reopens the bed progress
menu and resumes game-time acceleration, not the real-world elapsed time.
Closing the game has no offline effect. E/Esc cancels a loaded session.
When a session ends or is cancelled normal/test clock speed returns.
The old test-time toggle itself is still session-local, not saved.

## Winter preparation

The shovel changes the existing soil moisture field; no new crop or soil
fields are needed. Drainage preserves crop health/stress history and the
weather-day marker. Winter countdown and food/fuel estimates are derived
from the saved calendar, inventory, cellar and stove, not separately saved.

## Village and travel

Press E at the sign south of the farm plots to enter the village. Press E
at the sign near the village's western entrance to return. The same farm,
avatar, inventory, HUD, weather, time and survival model remain alive in
one world scene. Travel changes map and camera only, without an extra
simulated travel-time charge. The farm continues receiving minute and
day events while the player is away. Saving from the village stores the
same farm state plus the village location and local coordinates; F9 returns
to the saved map. Death and new-farm recovery work from either location.

Actual keyboard save/load and route tests (Linux isolated data directory):
```sh
test_data=$(mktemp -d)
XDG_DATA_HOME="$test_data" NORDGARD_VILLAGE_TEST_ISOLATED=1 godot --headless --path . res://tests/village_travel_test.tscn
rm -rf "$test_data"
```
