# Map Update Plan — "The Realm Seated" (2026-12-09)

Goal: a full expansion update that makes the realm map look production-ready,
connects friendly outside villages through trade, gives expansion real
benefits, and paces the storyline so growing a kingdom feels earned. Phone
web build is the acceptance target.

Sources: studio leads (game-designer, economy-designer, narrative-director,
art-director, world-builder, technical-director) briefed on this repo;
file-level claims below were verified by the main session because subagent
sandboxes cannot read this checkout.

## What already exists (do not rebuild)

- `realm_map.gd` (1,025 lines, data-only): 512 m realm, 256x256 tiles, one river
  with bridges and fishing spots, 5 rival settlements with populations and
  claims, relations (`RELATION_START` 50, friendly >= 65, hostile < 35),
  90 s traders with a small gold gift, gifts (+20 relation), vassalage
  (`SWEAR_AT` goodwill), raids and outposts. Its own save: `VERSION` 2.
- `village_realm.gd` renders it with streaming (tree chunks, nearest
  settlements only); `village_realm_life.gd` drives life.
- Settlements: Ashfen Hollow, Briarwatch, Cinderholt, Gallowmere, Thornvale.

## Workstream A — Trade and connection (economy)

From the economy design, to be tuned by playtest:

- Each friendly settlement keeps 2-3 stockpiles and wants others'. A caravan
  (reusing the 90 s trader, one cart max on screen) executes a standing
  buy/sell order set with one tap per village.
- Prices form per village from stock vs target: selling depresses, buying
  raises; stock recovers over time. Relations widen/narrow the price band.
  Roads/supply multiply throughput: connected = full capacity at 90 s,
  strained = half at 135 s, cut off = no caravan.
- Starting numbers: 90 s/135 s cadence; sell spread 40% narrowing to 20% at
  max relation; caravan capacity 40 units (~60 gold equivalent); village
  stock floor 25%.
- Exploit guards: village stock caps and restock, per-village daily trade cap,
  route slots capped by roads/market tier, relation decay when drained,
  sinks (parcel claims, route upkeep, market upgrades, new roads).
- Data lives in a new `data/trade.json`; trade state goes in `realm_map.gd`'s
  own save dict (a `trade` key), never the village save.

## Workstream B — Expansion benefits

Each is shown as a live number in the realm panel:

1. **Compounding outpost yield per claim** (measure yield/claim/minute).
2. **Supply as a real choice** (CONNECTED > STRAINED > CUT OFF); measure % of
   claims connected and wood spent on roads.
3. **Threat dividend** for patrolled land (measure mean threat, raid loss).
4. **Neighbour reveal on claim** (unseen -> seen per hour).
5. **Relation/trade bonus with adjacent rivals** (trades/hour, relation delta).

## Workstream C — Storyline pacing

- One scouting beat in Act 2; keep the Act 4 unlock; split Act 4's single
  quest into 3-4 expansion beats; Acts 5-8 supply/conflict pressure; Acts
  9-10 payoff. Fill the Chronicle gap between V and IX.
- Arc: reaching outward -> first contact -> trade or war -> first vassal
  oath (Act 8) -> all five neighbours choose sides (Act 9) -> the Realm
  seated with one empty chair (Act 10), then endless seasons.
- Four beats drafted in the existing voice: **The Long Table** (Issa:
  open trade with a friendly settlement and keep the road paved to its gate),
  **Salt and Terms** (Rue: deliver goods, read the terms), **Horn in
  Answer** (Old Bell: break the raid, gate standing), **The Weighted Oath**
  (Pale Envoy: take a vassal's oath, keep its banner colour).
- Neighbour archetypes (keep the canon region banners): lantern-keepers,
  wood wardens, soot-smiths, ferry fishers, caravan brokers. Each gets a
  want, a good, a flaw and a voice. Friendly ones warn before raids and
  shelter your people; hostility is earned and can be traded back.

## Workstream D — Map look (production-ready, phone-first)

Direction: same cozy-gothic world as the village, just wider.

1. **Elevation-band vertex colouring on the hills** (S, low risk, big gain).
2. **Settlement silhouette pass**: distinct roofline per town + lantern accent.
3. **Layered horizon haze** (2-3 mountain rings fading) so the 512 m edge
   reads as distance.
4. **River bank and bridge treatment** (banks, meander, arch highlights).
5. **Dusk palette shift + settlement glow** (M, medium phone risk: test).
6. Trade route lines drawn into existing tint meshes (no node per route).

Do not change: camera framing/scale, settlement placement readability, river
topology and crossings, warm-accent-on-muted-base palette logic.

## Workstream E — Technical build order (suite-gated)

Save compatibility first: bump `realm_map.gd` `VERSION` 2 -> 3, accept `[1, 2, 3]`,
default every new field when absent, and keep old outpost/settlement restores working.

1. Save/version migration + trade data model -> `test_realm`, `test_realm_life`.
2. Headless trade tick, caps, hostility gating -> `test_realm`, `test_expansion`.
3. Expansion benefits -> `test_realm_life`, `test_unite_vale`.
4. Storyline hooks -> `test_realm`, `test_territory_claiming`-equivalent in this
   repo is `test_expansion`; also `test_village_zoning` for zoning.
5. Map/relations UI concealment -> `test_village_zoning`, `test_phone_menus`.
6. Visual upgrade last -> `test_realm_terrain`, `test_reach_ground`, then a
   phone profile of the web build.

Relevant suites in THIS repo: test_realm, test_realm_life, test_realm_terrain,
test_expansion, test_unite_vale, test_reach_ground, test_village_zoning,
test_town_zoning, test_phone_menus.

Refuse to merge without a phone profile: any new per-route draw call or node
(caravan models, banner per partner), any raised tree-chunk/settlement/terrain
caps, any per-frame trade recompute.

Engine caveat: Godot 4.7.2 Compatibility, single-threaded web. Verify any visual
technique (shader route lines, MultiMesh per-instance colour, glow, AA) in
`docs/engine-reference/godot/VERSION.md` before promising it.

## Progress log

- **Trade model (in realm_map.gd):** per-settlement stockpiles, stock-driven prices,
  relation-narrowed spreads, standing buy/sell orders, daily caps, restock, vassal tithes.
  Realm save **VERSION 3** loads v1/v2 with defaults. Suites: test_realm 83.
- **Elevation-band hill colouring** in `ground_color()` (hollows / mid slopes / crests).
- **Seamless village-realm apron** (`village_realm.gd`): fills the old void band and
  rebuilds when a reach is claimed. test_realm_terrain 157, test_realm_life 57,
  test_expansion 84, test_reach_ground 19.
- **Blender nature set:** `realm_art/nature/gothic_oak.glb` (164 tris), `dark_cypress.glb`
  (92), `dead_tree.glb` (100); oak and cypress wired into the tree scatter by merging
  surfaces into one vertex-coloured mesh (same shape indices, no test-visible change).
- Captures: `docs/previews/map-update-realm-day.png`, `docs/previews/map-update-edge-night.png`.

Still open: trade panel UI, vassal defenders in raids, storyline beats, settlement
silhouettes, horizon haze, river-bank treatment, dead-tree species slot.

## Decisions (user, 2026-12-09)

- Trade: **full caravan economy, phased** (panel + caravan first, routes/caps second).
- Vassals: **tithes + keep their banner + send defenders when the manor is raided**.
- Map look first: **elevation-band hill colouring**.
- Supply: **cut the physical cart**, keep the abstract CONNECTED/STRAINED/CUT OFF state.

## Deliberate cuts / open questions

- **Supply cart**: the game-designer recommends cutting the physical cart and
  keeping only the abstract supply state. User decision needed.
- Trade depth (full caravan economy vs light surplus-for-gold), vassal payoff
  depth (tithes? banners?), and which look upgrade goes first are the user's
  calls before implementation.
