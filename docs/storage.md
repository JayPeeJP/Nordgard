# Storage and logistics (package 6)

Build **Lagerkiste** on the farm via B, for four planks (two planks returned
if demolished). Each chest occupies one 48px building cell, has a solid
collision body, and contains 16 permanent, independent slots. No chest is
provided for free. Additional chests can be built as needed.

- Press E near a chest. Pick a slot in either the ten-slot hotbar or the
  sixteen-slot chest. Choose **Lagre/Hent 1** or **Lagre/Hent stabel**.
- The quantity on the stack button reflects how many items currently fit.
  Matching stacks fill first, then empty slots. The destination's stack
  limits always apply; any remainder stays in the source. Tools can be stored.
- Select a nonempty slot and click **Bytt plass**, then click an empty or
  occupied slot on the same side. This moves or swaps the actual stacks,
  including their freshness. Click **Avbryt bytte** to cancel. Hotbar keys
  remain tied to their permanent positions (1–0).
- E or Esc closes the panel; walking away, resting, dying, entering the house,
  travel or opening the building/village menu also closes it.
- Only empty chests can be demolished. Retrieval is required before crafting,
  feeding, cooking, planting, trading or using stored tools.
- Food in normal chests ages at the same rate as carried food, including while
  the player is away. The purchased cellar remains a better option for
  perishable food. Exact freshness lots are transferred oldest-first; mixed
  batches are not reset or averaged.
- HUD total food and heating reserves include all built chests; individual item quantities and selected tool/crop are shown in the hotbar only. Estimates do not guarantee
  food remains fresh throughout that period.

Save version 19 writes the chest slot array inside each construction entry,
with null empty positions and complete item, amount and batch snapshots.
Validation enforces exactly 16 slots, legal items, stack limits, batch totals,
freshness, and the construction's normal footprint/position rules. Versions
18 and earlier retain previous contents without creating free chests.

Run `godot --headless --path . res://tests/chest_storage_test.tscn` for
actual B/E/keyboard/mouse interactions, exact transfers, reordering,
capacity, independent chests, spoilage, total reserves, save/load validation,
migration, and new-game cleanup. No remote access, automatic crafting from
storage, extra backpack, or drag-and-drop in this prototype.
