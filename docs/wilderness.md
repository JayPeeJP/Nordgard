# Wilderness: hunting, fishing and gathering

Walk to the marked **E: Til utmarka** sign beside the farm woodlot, and
press E. The return sign is on the western trail of the new map. The
farm and village stay alive in the same world tree. Construction stays
exclusive to the farm.

## Preparation

Build a workbench if you have not already done so. Press E by it and
choose the new recipe from the dropdown:

| Item | Cost |
|---|---:|
| Fiskestang | 3 wood |
| Jaktutstyr | 3 planks |

Crafting follows the existing atomic payment and inventory rules. Select
the appropriate tool by its hotbar key before using the corresponding
station. Berries require no tool.

## Activities and balance

| Activity | Daily attempts in normal conditions | Yield per attempt | Energy | Game minutes |
|---|---:|---:|---:|---:|
| Berries | 2 in summer/autumn only | 3 summer, 2 autumn | 2 | 20 |
| Fishing | 3 outside winter, above 0°C | 2 fish | 3 | 35 |
| Hunting | 2, or 1 in winter/snow | 2 meat in autumn, otherwise 1 | 6 | 60 |

Rain reduces fishing to 2 attempts and 1 fish per attempt; freezing
temperatures close fishing and prevent a berry harvest. Storm and
blizzard close all stations. Only successful actions consume a quota
and time; wrong tool, no bag space, exhaustion or no opportunities
do not. The whole catch must fit. All winter/temperature rules and
durations here are gameplay abstractions, not real hunting or food
preparation advice.

Attempts are counted per calendar day even if the weather changes,
player travels or reloads. Successful actions use the regular game's
minute simulation (hunger, cold, stove, food aging and calendar).
The current prototype gives a predictable yield, with no moving
animals, combat, fishing minigame or bait yet.

## Food

Select berries and press F to eat. Raw fish and game are perishable
but not edible. Select a raw catch and press E next to the lit wood
stove indoors (at least 15 minutes of fuel required). Cooking
converts one item, needs space for the result, uses 15 gameplay
minutes and preserves the fraction of remaining freshness before aging
during that time. Raw catches can also be placed on the **purchased**
drying rack, where 120 burning minutes are needed as before. All
perishable foods can be stored in the purchased cellar. No free
installations are added.

| Food | Satiety | Carried shelf life (game days) |
|---|---:|---:|
| Berries | 5 | 5 |
| Raw fish/game | Not edible | 2 |
| Cooked fish | 24 | 4 |
| Cooked game | 32 | 4 |
| Dried fish | 20 | 35 |
| Dried game | 28 | 35 |

These are initial balancing values. The wilderness is deliberately
separate from construction so existing farm layouts remain valid.

## Verification

Run `godot --headless --path . res://tests/wilderness_test.tscn`.
This covers actual input for travel, crafting, station interactions,
cooking, eating, winter/weather rules, time/energy, full inventory,
persistence, v16 migration, and new game reset. Verify the map layout
and difficulty in the normal graphical editor on the target platform.

## Slåttemarka (v18)

The meadow offers up to two hay-gathering actions per day in clear or
overcast summer/autumn weather above 5°C. Each takes 30 game minutes and
3 energy, yielding 8 hay in summer or 6 in autumn. Rain and winter
prevent harvest; the saved quota does not reset when weather changes.
Hay is used in sheep barns. See [livestock.md](livestock.md).
