# Character art bible — hybrid direction (pilot 2026-12-10, rollout looks pass 2)

Direction chosen by the user: **everything from reference B** (hoods, cloaks,
weapons, layered gothic outfits, gold trim, autumn palette) **at reference A's
little caricature proportions**. Hybrid reference:
`imagine_media/media-generation-manor-characters-hybrid-0-5795deb2-ebee-452f-ac07-dce7916ce1b8.webp`
(kept with the project notes, not shipped in the game).

## Pipeline facts (verified in repo)

- 37 `char_*` GLBs in `art/`, exported from the user's `Game Assets.blend`
  (never overwrite it; export isolated copies in a separate Blender process).
- `art/catalog.json` is the authoritative delivered-asset list; each character
  has a manifest with dimensions, triangles, clips and sha256.
- Pilot six today: ~930–1,196 triangles, ~1.73 m tall (warrior 1.54 m), one
  shared 64×64 palette material, skinned rig with named bones
  (`root/hips/spine/chest/head`, `handslot.l/r`, …) and clips
  idle/walk/work/death plus gather or attack.
- Runtime spawn: `village_game.gd::_update_actors` instantiates
  `char_<type>`; enemies reuse warrior/archer/builder/lumberjack with a
  faction tint.

## Pilot implementation (this branch)

No Blender/Godot in the build environment, so the pilot is a runtime dress
layer (`scripts/game/village_characters.gd`) over the untouched GLBs:

- **Proportions:** model scale `(1.08, 0.90, 1.08)` — wider, shorter, feet
  planted on the base-center pivot. Pilot height ≈ 1.56 m against ~2 m
  tier-1 buildings.
- **Hood:** hemisphere shell on the `head` bone, pushed back so the face
  stays open, gold-trim torus rim framing the face.
- **Cloak:** flattened tapered cone on the `chest` bone down the back,
  darker shade of the hood colour, gold clasp at the chest.
- **Back prop:** one oversized silhouette prop per profession (below).
- Attachment transforms are solved from the skeleton rest pose at spawn, so
  they hold whatever scale the importer baked in, and follow animation.
- Enemies are **not** dressed: faction tint remains their read.
- Clips, catalog, manifests and saves are unchanged.

## Silhouette rules (all professions, pilot and rollout)

1. Profession must read at phone zoom (~24 px tall) by **hood colour + held
   prop + back prop** alone; faces and trim are close-up reward only.
2. Hood colour is unique per profession family; trim is always gold-family
   (`d4b275` and neighbours) — trim never carries profession identity.
3. Props are oversized ~1.4× realistic; if it reads at 24 px it's right.
4. Palette stays in the shared autumn family: russet, moss, wheat gold,
   warm stone, moonlit navy. No saturated primaries.
5. Triangle budget: base GLB ≤ ~1.2k today; dress layer adds < ~400 tris
   (low-segment primitives, shadows off). Baked remodel target ≤ 2.5k total.
6. One shared palette material per character; dress colours are flat
   `StandardMaterial3D` roughness 0.92, cached per colour.

## Pilot six specs

| Profession | Hood | Trim | Back prop | Held prop (existing) |
|---|---|---|---|---|
| builder | russet `7a4a2b` | gold `d4b275` | plank bundle | hammer |
| farmer | wheat tan `b08a4f` | pale gold `e3c98a` | wheat sheaf | sickle |
| lumberjack | fur brown `5d3d26` | tan `c9a06b` | carried log | felling axe |
| archer | moss `44583a` | gold `d4b275` | quiver + fletching | bow |
| warrior | moonlit navy `2c3a55` | gold `d4b275` | gold plume crest | sword + shield |
| mason | warm stone `6b6259` | stone gold `cbb79b` | stone block | trowel |

## Blender pass still needed (honest limits)

- Bake hood/cloak into the meshes with real cloth shapes (pointed hood peak,
  cloak drape/hem), reproportion the rig itself (bigger head, shorter legs)
  instead of non-uniform model scale, and re-export through the catalog
  pipeline with updated manifests.
- DONE in looks pass 2 (runtime layer): all 37 professions have a unique
  hood colour and a family back prop (sack, basket, lantern, book, shield,
  polearm, pick, crook, bell, ingot, hide, fish, barrel, scroll added to
  the pilot six props); `dress()` is wired at village actors, realm and
  town walkers, the realm fisher, travellers, tower sentries (scale
  preserved) and friendly battle-view armies. Enemies/warbands stay
  faction-tinted and undressed.
- Verify at phone zoom, day and night, against buildings; check hood/cloak
  against work/attack/death clips for clipping (especially bow draw and
  chopping), and iPhone Safari frame cost with a full village dressed.
