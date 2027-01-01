# Village social system (package 1)

Press E near a resident to open the conversation panel. E, Escape, or Lukk
closes it; moving away, travel, nighttime absence and death also close it.
The world, calendar, NPC routines, player hunger and temperature keep running.
F5/F9 retain their ordinary behavior. No real-world time or online service is
required.

## Dialog and trust
Each profile in `data/residents/` has individual work, community, weather and
winter lines; weather and days to winter are taken from the live world. Trust
starts at 25/100 for each resident, is independent and clamped to 0–100.

- A helpful or unhelpful answer changes trust +2/-2, once per resident per day.
- Giving one supported good transfers the exact item to their stock and earns
  +4 trust, once per resident per day.
- The first successful trade per resident each day increases trust by one.
  Subsequent trades still transfer goods, without awarding more.
- Trust at least 50 unlocks favorable exchange rates and warmer greetings;
  trust below 15 gives a guarded greeting. At 75 the status is Nær.

## Trade
During a resident's WORK schedule (07:00–11:30 and 13:00–17:00), choose a
preconfigured barter offer. There is no currency yet: buy/sell by exchanging
resources. Offer prices and initial stock are editable in the profile.
Goods: wood, potatoes, carrots, dried potatoes, dried carrots. Essential tools
are excluded. Each resident has finite stock, capped at 200 per good. Stock is not magically replenished; the living-village system now models
production, consumption, preservation and neighbor transfers. Stored perishable goods age at cellar rate; outgoing
food retains the exact original freshness, not a new shelf life. The UI shows
remaining quantity and approximate carrying shelf life of the oldest lot.

Both sides are checked before committing a transaction. The hotbar exchange is
planned on a copy (oldest batches within the selected stack first, then other
stacks); payment can free a slot for the received item. Failed exchanges leave
both sides unchanged, including food age and trust. No food or wood is dropped
on the ground during trade. No passive trades happen while the player is away.

## Persistence / next steps
The save format is now v16, with v13 retaining the same social ledger and v14 introducing villager life.
The stock is shared with the living-village system, including help requests
and death. See [living-village.md](living-village.md). The present dialogue
is topic-based, not a full scripted quest tree.

Automated test: `godot --headless --path . res://tests/social_test.tscn`


## House installations

Ingeborg's **Byttehandel** and **Utstyr** tabs both offer one-time barter purchases in working hours. Other residents show the seller name in the Utstyr tab:
24 wood for a cellar (120 food units) and 16 wood for a drying rack (10 units).
Payment goes directly into the seller's finite wood stock, and the purchased
installation appears at its fixed location in the farmhouse, not in the
hotbar. If her resident dies, Olav or Sigrid (in that order, if alive) can
take over equipment orders. The prices are initial balance values.
