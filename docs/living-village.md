# A living village (package 2)

The same finite stock from barter now feeds and heats each resident. The
village simulates when the player is away or sleeping. No separate hidden
supply is created per trade. The simulation uses deliberately tunable game
values, not medical or historical physiology.

## Hourly survival / daily work

- Each game hour, hunger consumes one satiety point; when hungry the resident
  eats the oldest actual food item. One wood heats the abstract home for six
  hours in cold conditions. The home warms/cools toward a bounded temperature;
  workplace exposure includes shelter/clothing. Hunger, cold, heat and illness
  reduce health. Cold/low satiety build illness; adequate food/warmth allow
  recovery. At zero health the resident dies permanently in that timeline.
- At 17:00, once per total day, each living resident works and gathers products.
  Profile `daily_production` defines quantities. Summer/autumn provide more
  food, frost/heat and bad weather decrease harvest, winter yields no fresh
  crops and less wood, and serious illness/low health reduce or stop output.
  These are abstract household production, not visible individual farm plots
  or a full economic production chain.
- Surplus vegetables may be converted to dried food (up to four raw units
  for one wood). Freshness comes from actual preservation, not arbitrary
  refreshing during trade. Neighbors transfer actual surplus goods, retaining
  existing batches, to those low on reserves. Dead residents cannot work,
  share, trade, receive gifts or complete requests. Their unused stock remains
  in the abandoned ledger and perishable goods still age.
- Trade protects at least one day's food points and four logs in cold weather
  when the NPC sells those goods. NPC food stocks age at cellar rate as before.

## Help requests

Press E at a resident, then **Hjelp**. Requests arise when the person has below
two days of stored food or their satiety is low; wood requests arise when
wood falls below six in cold weather or near winter. Accept a request and
deliver goods in one or multiple deliveries using the real hotbar. Food
requires 24 game food points (mixed edible items count their satiety values);
wood requires four logs. Completion grants up to +6 trust per type per day.
A request can be resolved by the village itself if reserves recover
sufficiently, without granting player trust. Death cancels active requests.
No task is automatically accepted on the player's behalf.

The **Bygda** button in the HUD opens an overview from either map: alive/dead,
health, hunger, body/home temperature, illness, food and wood and current
requests. Dialogues mention lost villagers, and dead villagers disappear from
the daily schedule. Trade and help are unavailable to them. There are no
physical funerals, separate interiors, contagious disease or new settlers yet.

## Save and test

Schema v14 preserves all life/request/death state; v13 stock and trust are
retained intact during migration, and life starts at initial values. New game
resets the entire settlement. Prices, output, survival and quest thresholds
are prototype balance, and winter is not guaranteed lethal.

`godot --headless --path . res://tests/living_village_test.tscn`
The first-winter test also reports village outcomes for each seed.
