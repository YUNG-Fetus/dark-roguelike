# Crypt of Embers (working title)

A dark medieval fantasy pixel-art roguelike. One hero, a staged run through a
crypt, **auto-battle** combat, heavy loot, skill evolutions, and choices that
change your gear and your hero's look. Built with **Godot 4.8** and GDScript.

## How to open and play (Windows)

1. Download Godot 4.8 (the standard version, not .NET) from https://godotengine.org/download/windows/ and unzip it. There is no installer: just run the `.exe`.
2. Get this project onto your PC: on GitHub use **Code > Download ZIP** and unzip it (or `git clone` it).
3. In Godot's Project Manager click **Import**, browse to the folder containing `project.godot`, select it, and click **Import & Edit**.
4. The first open takes a few seconds while Godot imports things. Ignore the "Godot Engine" version warnings if any appear.
5. Press **F5** (or the play triangle top right). The game opens in a window.

## Playing the latest version in your browser

Every change that lands on `main` is rebuilt automatically as a web game. Open the
link on the repo's **Settings > Pages** screen and refresh it to see the newest version.
No downloading or importing needed. (To change the game itself you still use Godot, as above.)

## The world and expeditions

You live in **Embervale**, a clickable map. Places: Town Square, **Shop**, **Trainer** (your grindable skills),
**Stash** (inventory), **Tavern** (meals that buff your next expedition), **Forge** (enhance gear), the
**Shrine of Embers** (meta tree) and the **Expedition Gate**. Gear you wear at home goes with you;
the staged crypt run is an *expedition*. When it ends, gold, items and skill xp come home. If you die you keep what you
wear, half your gold, and each carried item has a 50% chance to be lost.

## How to play

* Pick a starting weapon, then pick a path on the map each stage.
* Fights are automatic. **1 / 2 / 3 / 4** (or click) set speed 1x, 2x, 4x, 8x. **Space** pauses.
* Keys: number keys pick cards and open places on the map, **Escape** returns to the map, **Space/Enter** presses the main "Continue" button.
* After fights: equip or scrap loot, and pick a skill on each level-up (keys 1, 2, 3 work too).
* Every level-up offers **5 skill cards**. Skills carry **tags** (Fire, Frost, Blade, Volley, Blood, Ward, Swift, Poison, Shadow, Holy, Lightning, Beast, Curse); matching tags boost each other and make you more likely to be offered that tag again.
* At levels **5, 10 and 15** you **evolve**: pick 1 of 3 evolution cards (tiers 1 to 3). What you can pick depends on your skills, and your pick reshapes which skills you are offered afterwards.
* After every run you earn **Ember Shards**, spent in the **Meta Tree** on the main menu. Progress is saved automatically.
* Event choices push you toward a light or dark oath, which changes your cape and bonuses.
* The top right of a battle shows how you compare to the fight. When you are **Overpowered** you behead enemies in slow motion; when **Outmatched**, heavy hits stagger you and you can be overrun.

## Where things are

| Path | What it is |
| --- | --- |
| `scenes/main.tscn` | The only scene you open. `main.gd` builds every menu screen from code. |
| `scenes/battle.tscn` | The battle arena. |
| `scripts/main.gd` | Flow between screens: start, map, events, shop, loot, level-up. |
| `scripts/battle.gd` | Auto-battle, scripted gore and defeat moments. |
| `scripts/autoload/run_state.gd` | The current run (`Run`): HP, gear, skills, stats. |
| `scripts/systems/game_data.gd` | **All content and numbers**: weapons, affixes, skills, events. Start tweaking here. |
| `scripts/systems/item_factory.gd` | Random loot generation. |
| `scripts/systems/pixel_art.gd` | Placeholder pixel art drawn from text, with layered hero gear. |
| `data/skills.json`, `data/evolutions.json`, `data/meta.json` | **Skills, evolutions and the meta tree.** Add or tweak entries here, no code needed. |
| `scripts/autoload/home.gd` | Your character at home: gold, gear, backpack, stash, skill xp, saving. |
| `scripts/hub_screens.gd` | The world map and every place on it. |
| `data/hub.json`, `data/grind.json` | Places and scenes, meals, danger levels; grindable skills and their levels. |
| `scripts/autoload/meta.gd` | Saving and the meta tree logic. |
| `ART_WISHLIST.md` | The art we would need to replace the placeholders. |

## Notes

* Placeholder art is drawn by code, so there are no image files yet.
* Numbers marked as guesses in comments (matchup thresholds, balance) need tuning by feel.

## Testing

`godot --headless --path . res://tests/smoke.tscn` plays full runs automatically and prints a summary. Look for lines starting with `ERROR` or `WARN`.
`BALANCE_RUNS=8 BALANCE_DANGER=0 godot --headless --path . res://tests/balance.tscn` plays expeditions with a smarter bot from a fresh character and prints the win rate (danger 0, 1 or 2).
