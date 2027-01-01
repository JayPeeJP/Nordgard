# Construction and crafting (package 3)

## Player actions

- **B** or **Bygg / håndverk (B)** in the HUD opens the menu outside on the farm.
- Select a structure and move the mouse to a grid cell. Green is valid, red is
  blocked; the status line gives the reason. Left click builds (or demolishes).
  You can keep placing the selected type while materials and energy last.
- **R** turns fences and gates 90 degrees. **Esc**, right click, B or E cancels
  placement; no materials are reserved/spent until confirmation.
- Stand near a workbench and press E; the same menu now enables the plank
  recipe. Two wood become two planks, if the complete output fits. Wood is the
  current prototype material; separate timber and firewood can come later.
- E opens/closes a nearby gate. An open gate never blocks movement; its
  interaction collider remains. Closing while the player overlaps it fails.
- A built field starts untilled with the normal soil moisture. Use the normal
  hoe, seeds, watering can and shovel. It grows with the shared weather clock.
- **Riv egne bygg** removes only player-built structures. Occupied growing
  beds must first be harvested or cleared. Refund is partial; if no inventory
  space is available, a real world item is dropped beside the player.

| Structure | Material | Cost | Partial refund |
|---|---|---:|---:|
| Workbench | Wood | 8 | 4 |
| Fence | Plank | 2 | 1 |
| Gate | Plank | 3 | 1 |
| Farm plot | Plank | 3 | 1 |

Crafting costs 1 energy; building costs 2; demolishing costs 1.
The player must be alive, awake and outside the farmhouse, within 150 pixels
of the site (65 pixels for crafting). Cells use a 48-pixel grid and cannot
overlap another build, the starter plots, remaining trees, house/access
footprint, woodlot, village entrance, arrivals, player or ground drops.
The starting house, purchased cellar and drying rack cannot be relocated
or constructed from this menu. Buildings are deliberately basic prototype
art and no animals, roofed buildings, or custom terrain yet.

## Implementation

BuildCatalog declares costs and deterministic site geometry.
FarmConstruction owns the active session and cell-keyed nodes inside the
persistent farm scene; BuildPiece provides the workbench and gate interaction
and fence/gate physics. BuildPanel owns UI and mouse feedback. Dynamic plots
reuse FarmPlot serialization, crop simulation and world drops, rather than
duplicating farming logic. Inventory.plan_exchange keeps crafting atomic,
including a full hotbar whose payment frees a slot. A placement, cancellation,
or rejected action never grants items.

Version 16 saves the sorted build registry separately from the fixed starter
plots. It restores orientation, gate state, and crop data. The old v15 equipment
flags are kept, older saves have no built structures, and new games reset all
built objects. See save-system.md.

## Verification

`godot --headless --path . res://tests/construction_test.tscn` exercises real
B/E/R/Esc input and pointer clicks, crafting, costs, collisions, planting,
growth, save/load, malformed construction rejection, overflow refunds,
outdoor restrictions, migration, and a fresh restart. Use a separate local
save in manual gameplay.

## Additional recipes (v17)

The workbench recipe selector also supports a fishing rod (3 wood)
and hunting gear (3 planks). These are durable hotbar tools and are
not granted at the beginning. All crafting still costs one energy and
requires room for the complete output. See [wilderness.md](wilderness.md).

## Animal housing (v18)

A coop costs 6 planks and holds 3 hens. A barn costs 12 planks, takes four
grid tiles, and holds 2 sheep. The full footprint is reserved; buildings
cannot overlap it. Click any occupied tile when demolishing a barn.
Buildings with live animals, stored feed or uncollected products cannot
be demolished. Empty housing does not grant animals; orders are made
in the village. See [livestock.md](livestock.md).

## Storage chests (v19)

Build a chest for 4 planks (2 returned on demolition). Each chest has 16
independent item slots and can be opened with E. Only empty chests can be
demolished. See [storage.md](storage.md).
