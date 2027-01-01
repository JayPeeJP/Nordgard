# Village residents (prototype)

The village now has three reusable resident instances: Ingeborg (merchant),
Olav (blacksmith), and Sigrid (farmer). Their persistent identity, occupation,
personality, greeting and temporary clothing/hair colors are editable
`ResidentProfile` resources in `data/residents/`. IDs are stable and should
not be renamed once relationship/commerce/survival save state is introduced.

Residents use the existing E interaction system, with a non-blocking interaction
shape (layer 4). A conversation panel now identifies the person and current activity and
exposes contextual conversation, barter and gifts. See [village-social.md](village-social.md).

## Routine (shared game clock)

| Time | Activity |
| --- | --- |
| 06:30–07:00 | Walk from evening spot to work |
| 07:00–11:30 | Work |
| 11:30–12:00 | Walk to break |
| 12:00–12:30 | Break |
| 12:30–13:00 | Walk back |
| 13:00–17:00 | Work |
| 17:00–17:30 | Walk to evening spot |
| 17:30–21:00 | Leisure |
| 21:00–06:30 | Offstage, not visible or interactable |

Movement uses linear interpolation between marked positions at game-minute
intervals. It is deterministic even if the player sleeps, uses test time,
visits the farm, or loads a save. The schedule itself needs no independent position save; the v13 social ledger stores trust and stock, and v14 stores survival and requests.
There are no simulated interiors yet; residents disappear overnight.

## Editing the map

In `scenes/world/village.tscn`, the three residents are grouped under
`Residents`. Each uses the reusable `scenes/residents/village_resident.tscn`.
Work markers are children of the corresponding buildings (Sigrid works
temporarily near the meeting house), so moving a building moves its work
point. Break and evening markers live under `RoutineSpots`. Drag the markers
or change a resident's exported marker references as the layout changes.
Keep the straight segments between markers clear of buildings and the well.
Actual interiors, pathfinding, character sprites and animation are deferred. The village survival simulation abstracts homes and workplaces. A dead resident no longer follows the schedule or interacts. See [living-village.md](living-village.md).

## Automated test

`godot --headless --path . res://tests/resident_test.tscn`
