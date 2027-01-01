# Livestock and expanded farming (package 5)

A fresh farm still starts without animals, animal buildings or purchased
house installations. The existing workbench, building grid, village
trading, inventory and weather systems are reused.

## Building and buying animals

Use **B** or **Bygg / håndverk** outdoors on the farm.

| Building | Footprint | Cost | Capacity |
|---|---:|---:|---:|
| Hønsehus | 1 × 1 | 6 planks | 3 hens |
| Sauefjøs | 2 × 2 | 12 planks | 2 sheep |

The barn reserves all four cells and physically blocks movement. Its
top-left tile is the placement anchor; any of the four can be used when
demolishing it. Animals and stored feed/products must be removed before a
building can be demolished (living animals cannot yet be sold or relocated).

Visit the current landhandler in the village during working hours and use the
new **Dyr og fôr** tab. If the original landhandler has died, the existing
living-seller fallback applies. Purchases are delivered directly to the
first compatible building with space, in grid order. There is no animal item
in the hotbar, no free purchase and no daily stock reset by loading.

| Order | Payment | Daily order limit |
|---|---:|---:|
| 1 hen | 5 wood | 2 |
| 1 sheep | 12 wood | 1 |
| 8 oats | 3 wood | 2 |
| 8 hay | 5 wood | 2 |
| Sell 2 wool for 5 wood | 2 wool | 2 |

The trader receives the actual wood payment and wool; wood received in a
wool trade comes from the trader's stock, with the same cold-weather reserve
protection as ordinary trading. Oat/hay stock and animal deliveries are
abstract daily order quotas, not simulated NPC herds or fields.

## Feed and care

- **Oats** (havre) can be sown on tilled land using the existing crop
  system. They mature after 10 days and yield up to 9 units, depending on
  crop health and harvest window. Oats are dry grain for planting and hen
  feed, not a player food item.
- **Hay** (høy) can be gathered from **Slåttemarka** in the existing
  wilderness in summer/autumn when clear or overcast and at least 5°C.
  A successful E action consumes 3 energy and 30 game minutes, yields
  8 hay in summer or 6 in autumn, and is limited to two actions per day.
  Rain, snow, storms and winter close the site. The output is considered
  ready-to-store hay in this prototype; mowing/drying are not separate steps.
- Both dry feeds can be stored in the respective animal building, up to
  60 oats or 120 hay. They do not require a root cellar.
- At a building, press **E** to see each animal's health, food, water
  and production progress. Deposit 1, 10 or all available appropriate feed,
  or withdraw stored feed if there is space in the hotbar.
- Select the existing watering can and click **Fyll vanntrau**. A fill
  holds 9 units for hens and 6 for sheep. Water comes from the existing
  abstract watering-can system; no separate well or frozen water simulation
  is introduced.
- Use **Vinterisoler** once (4 planks for coop, 6 for barn) to increase
  shelter protection by 8 game degrees.

## Daily simulation

Each animal has a persistent ID, health, satiety, hydration and production
progress. At the day boundary the animals consume stored feed and water.
This continues during sleep and when the player is in the village or
wilderness. Newly purchased animals start healthy and do not consume the
previous day's ration. A repeated weather/day signal or a reload cannot
produce another day's goods.

| Animal | Feed per day | Production |
|---|---|---|
| Hen | 1 oat | 1 egg per well-tended day; half rate in winter |
| Sheep | 2 hay if not grazing | 2 wool per 5 well-tended days |

Sheep automatically graze when the season is not winter, the temperature
is at least 5°C, and weather is not snow or storm. This is a prototype
pasture abstraction: fences are not yet required and animals are displayed
at their building rather than roaming. Water use is one unit per animal
per day (two above 25°C). A full three-hen/two-sheep farm needs
84 oats and 112 hay for a standard 28-day winter. The coop must be
refilled from stored grain at least once, while one full barn hay store
can hold the entire sheep ration. Refill water regularly.

Hunger and thirst reduce health when neglected. Cold beyond the species'
shelter threshold reduces health and pauses production; healthy, well-fed
and watered animals recover when sheltered. Prolonged neglect can kill
animals. The HUD shows the number of animals and buildings needing care,
and the care panel reports losses. Dead animals free capacity.

Eggs collect in batches in the coop (18 maximum) and spoil in game time,
including if not collected. Collecting preserves freshness. Eggs restore
18 in-game satiety and last up to 7 game days in the hotbar; the purchased
cellar works as for other perishables. Wool is nonperishable (20 units
maximum in the barn) and can be sold in the village.
Products are only generated while care conditions are met; full storage
does not grant additional product. All quantities are game balancing
values, not real-world animal feeding advice.

## Save compatibility

Save version 18 retains all prior building, wilderness, village and
equipment records. Animal state is nested in each coop/barn's construction
entry, including uncollected eggs and exact age batches. The new hay quota
and livestock market quota are also saved. Version 17 saves keep their
existing structures, fish/hunting/berry quotas and equipment, and initialize
only the new hay/market state. New buildings have no free animals.

## Verification

`godot --headless --path . res://tests/livestock_test.tscn` tests actual
build/menu/input, purchases, resource transfers, animal simulation, save
and migration, rejected invalid saves, cold and neglect.

`godot --headless --path . res://tests/livestock_winter_test.tscn -- --seed=2026`
runs all 28 winter days for three hens and two sheep with prepared
insulation, feed and water. Test seeds 2026, 7 and 19 use the real seasonal
weather/day signals. The scenario isolates animal care from the player's
minute-by-minute survival; ordinary first-winter testing is separate.
Graphical farm layout and economic balance still need manual playtesting.
