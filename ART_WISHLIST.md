# Art wishlist (replacing the placeholders)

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
