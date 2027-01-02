# Village economy (package 7)

## Trading

Speak with any living village resident during their work hours and open
**Handel**. The existing **Byttehandel**, gifts, help and wood-paid orders
remain unchanged. The wallet holds integer *skilling* independently of the
ten-slot hotbar, starting at zero. The HUD and market show the wallet.

- Choose **Selg varer** or **Kjøp varer / bestill**, set the exact quantity
  (1–20), then click a commodity. Only carried goods (sell) or actual NPC
  stock (buy) are shown. Exact totals and per-item prices are displayed.
- Sell wood, planks, crops, preserved food, berries, raw/cooked/dried fish
  and game, eggs, wool, oats and hay. Each resident has a separate purse
  and actual inventory. Sales send items and their food batches to that
  NPC; purchases remove the same stock and transfer money in reverse.
- Prices depend on stock levels, food or cold-weather fuel shortages,
  winter and trust. Trust of 50+ grants more favorable prices. Sell
  prices remain below buy prices across the entire pressure/trust range.
  These are prototype gameplay values, not historical price estimates.
- The transaction is rejected if there are insufficient goods, coins,
  free slots or stock capacity. Residents retain essential food and fuel;
  cash does not bypass survival restrictions. Trades still award at most
  one daily trade trust point, shared with barter.
- **Kjøp varer / bestill** also offers the existing installations and animal
  and feed orders at the current living landhandler. Payment in skilling
  is an alternative to wood, using the same housing and installation checks,
  the same one-time installations and the same daily livestock-order limits.
  Imported feed/animals are the existing bounded order service, not stock
  acquired from the NPC's personal pantry. Each service price is four
  skilling per existing wood-cost unit, with the trust discount.
- Cash transactions do not draw from chests; move goods to the hotbar first.

## Village simulation

Each resident starts with a finite purse (Ingeborg 60, Olav 45, Sigrid 50,
maximum 250). No automatic unlimited refill. Every seventh game day at 17:00,
after work and neighborhood aid, living NPCs sell up to six surplus items to
passing traders for the catalog base price. They export nonessential goods
first, and only food/wood above substantial reserves (seven days of food,
48 wood retained). No sale means no incoming coins. The next trade day is
shown in the wallet tooltip.

Expanded edible products are consumed through the existing village hunger and
neighbor aid logic. A working resident can cook up to four raw fish/game in
one workday using one actual wood, retaining the source freshness fraction.
Cold conditions protect the last four wood. NPC stock still ages in the
existing village food-storage model; no free food is granted on sale.

## Persistence and testing

Save version 20 adds the wallet, three purses and last outside-market day,
and validates supported expanded village stock. Save version 19 and older
retain farm, inventory, chests, animals, equipment, residents and stock;
only the new currency ledger initializes. A new farm resets all balances.
The outside-trade schedule cannot export twice after reloading the same day.

`godot --headless --path . res://tests/village_economy_test.tscn` verifies
real E/market/item clicks, quantity, prices, coin conservation, ownership,
capacity, stores, fresh lots, cash orders, shared limits, NPC cooking,
weekly sales, save/load, migration and reset. No loans, tax, money items,
automated business, NPC-to-NPC cash trade or historical currency simulation.
