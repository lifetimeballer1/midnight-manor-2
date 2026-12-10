# Terrain & forest — looks pass 2 (2026-12-10) and the clearing step

User directive: the map is very flat; wants hills, forests you can cut down
to reach town, a more interactive map that looks like a real game. Looks
first; gameplay perfection after. No balance/save changes in this pass.

## What already existed (verified in repo)

- Realm is a 512 m world (`realm_map.gd`): rolling hills (`HILL_HEIGHT`
  12.5 m), knolls, a winding river, mountain ring, biome ground colours.
- Trees stream per 64 m chunk as MultiMesh (`trees_in_chunk`), phone-thinned.
- BUT hills faded in radially 62–100 m from home and realm trees were
  cleared from a 52×48 m box, so everything the player sees around town was
  a flat, bare disc. That was the flatness.

## Done in looks pass 2 (visual only)

- **Hills start at the fence.** Hill fade is now box-distance from the
  buildable village+expansions box (`HOME_BOX` 42×38 m half-extent, flat
  inside — the build grid is untouched) rising over 55 m past it
  (`home_calm()` in `realm_map.gd`). Expansion-plot corners stay flat.
- **Wooded ring.** `SCENERY_CLEAR` shrank to 44×40 m (just past buildable)
  and tree chance near home is floored at 0.5 in meadow/wheat, thinning to
  biome density further out: town reads as carved from forest.
- Performance unchanged in shape: same MultiMesh chunks, same caps; the
  ring only fills chunks that already stream near home.

## Interactive clearing — spec for the gameplay pass (not built here)

Cutting forest to reach/expand town touches saves, pathfinding and balance,
so it belongs to the function pass. The safe design, reusing existing parts:

1. **State:** realm save gains `cleared: Array[Vector2i]` (2 m tile coords),
   additive with field-by-field fallback like v3/v4 fields. Old saves load.
2. **Trees:** `trees_in_chunk` skips trees whose tile is in `cleared`
   (deterministic placement makes this stable); chunk rebuild on clear.
3. **Action:** tapping a ring tree tile inside home claim offers "Clear
   forest" — lumberjack walks out (existing traveller/actor pathing on
   `realm_walk_y`), chops (work clip), tree falls (existing poof/fall FX),
   yields wood via existing resource grant. Cost: time only, no new sink.
4. **Reach:** cleared tiles become ordinary ground; town zoning/deeds may
   then claim them (existing deed flow), which is "cut down to reach town".
5. **Regrowth:** optional slow regrow outside home claim only, so clearing
   inside your land is permanent and readable.
6. **Guards:** never clear inside settlements' `SITE_CORE`, river banks, or
   under buildings; cap concurrent clearing jobs for phone perf.

Risks to verify then: chunk rebuild hitch on clear, walker pathing through
standing ring trees, save migration, and wood income vs lumber buildings
(balance — tune yield in the economy pass, not before).
