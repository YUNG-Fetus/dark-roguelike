# Art wishlist (replacing the placeholders)

**Update (Dec 2026):** all art now goes through `scripts/systems/hires.gd` (sprites get 4x the pixels, smoothed edges,
thin outlines, top-left lighting and a muted palette) and `scripts/systems/scenery.gd` (ground, trees, rocks, houses,
the gate and the arena floor are painted by code at the same finer resolution, Loop Hero style). Real hand-drawn art
can still replace any of it later; textures are stored at `HiRes.RES` (2) times their on-screen size.

Everything on screen is currently drawn by code in `scripts/systems/pixel_art.gd`.
Target style: **16-bit pixel art, grimdark**. Hero is 16x24 px today and drawn
3x on screen; real art can be larger (32x48) as long as every layer shares one size and anchor point.

## Hero (layered, one PNG per layer, same canvas size and anchor)
- Body base (skin, underclothes), cape (3 oath colorways: Wanderer, Shadowbound, Lightbearer)
- Armor layers per rarity (Common to Legendary), helm layers per rarity (cap, great helm, horned, crowned)
- Weapon sprites per type (sword, axe, bow, staff), each with rarity tint or variants
- Animations for each layer set: idle, walk, attack swing (per weapon), hurt, stagger, death
- Trinket glow or aura overlays; extra marks for dark/light oath (eyes, scars, halo)

## Scripted moments
- **Execution** (hero overpowered): several beheading animations (slash, spin, overhead), enemy headless-body frames, flying head sprites per enemy, blood-fountain sprite sheet
- **Stagger / hurt** (hero outmatched): knocked back, bleeding, kneeling frames
- **Defeat**: collapse animation, enemies swarming, death splash, grave or red-fade card
- Gore extras: gibs, bone pieces, larger floor stains, per-enemy death variants

## Enemies
- Skeleton, bat, brute, cultist, Hollow Knight boss: walk, attack, hit, death (plus headless variants)
- Elite/champion look variants

## Environment and UI
- Floor tileset and walls per stage (crypt, catacombs, ossuary, throne room)
- Map node icons, item icons per slot and rarity, skill icons, UI frames, pixel font
- Particle sprites: fire, frost, lightning, blood, projectile art

## Audio (later)
- Hits, executions, bone crunches, ambient dread, music for map, battle, boss

## Hub (Embervale)
- A painted or pixel world map background with the 8 locations (currently coloured boxes on dark tiles)
- One static scene illustration per place: Town Square, Shop, Trainer, Stash, Tavern, Forge, Shrine, Expedition Gate (currently rectangles listed in data/hub.json)
- Item icons for every slot and rarity for the inventory tiles
- Skill icons for the 15 grindable skills

## Animation sets for a Baldur's Gate look (what we would need)
Everything below is currently faked in code (bobbing, leaning, lunging, tinting). Real art needs frames per direction (at least left/right; ideally 4 or 8 directions for the free-roaming feel).
- **Hero (layered, so gear shows):** idle (breathing, 4 to 6 frames), walk (6 to 8), run, attack per weapon type (sword slash and thrust, axe overhead and sweep, bow draw and release, staff cast), hurt/flinch, stagger/kneel, death (collapse and fall), victory pose, level-up flare. Each layer (body, cape, armor, helm, weapon, off-hand, later rings and gloves) must share frame size and anchor.
- **Execution set:** 3 to 5 beheading and finishing-move animations (slash, spin, overhead cleave, thrust), each with hero frames, victim frames, a flying head sprite sheet and a blood spray sheet.
- **Each enemy type:** idle, walk, attack (melee swing or cast), hurt, death variant A (fall), death variant B (shatter or burn), and a headless-body version. Bats need a flap loop. Bosses need a telegraph frame for each attack.
- **Elites and champions:** an aura or armor overlay for each type rather than a tint.
- **Effects:** fire, frost, poison cloud, holy light, lightning arcs, curse sigils, orbit blades, hit sparks and projectile trails as small looping sprite sheets.
- **Hub:** idle loops for the shopkeeper, trainer, smith (hammering), tavern keeper, shrine flames, and gate torches.


## Gear layers (added with the equipment system)

The hero sprite is built from layers drawn in code (`scripts/systems/pixel_art.gd`, `LAYERS`). Real art would be
one transparent 16x24 PNG per layer and per rarity tier, stacked in this order: cloak, body, clothing (trousers,
shirt, socks, belt, gloves, mask, hood), armor (greaves, boots, tassets, chest, gauntlets, vambraces, pauldrons,
gorget, helm), outer (tabard), then small jewelry marks. Also wanted: off-hand art (shield, quiver, spellbook, vial,
holy symbol, relic, lantern, censer, trophy), the Strider's hound and the Bonewarden's skeletons, flower patches,
and a spectral/ghost look for high seep.
