# AstaPS Command Reference

Commands below follow AstaPS's picocli command syntax (verified on recent AstaPS builds). Older Grasscutter forks may use positional arguments instead of `--flag=value`.

Commands can be run in two ways:
1. **In-game chat:** Open the Friends list and message the `Server` bot with a leading `/` (for example, `/unlock all`).
2. **Termux console:** Attach with `tmux attach -t genshin` and append `@<UID>` (for example, `give @1 201 -n=999999`).

> **Important `/give` syntax note:** Always use `=` between flags and values (`-n=999`, `-l=90`, `-r=5`). Separating them with a space (`-n 999`) triggers AstaPS's legacy syntax converter, which misinterprets the number as `--main-stat=...` and rejects the command.

---

## Quick Account Setup

Wait until the opening cutscene finishes and you can move on the beach before running these commands:

```text
/quest forcefinish all
/unlock all
/unlock map --force
/prop player_level 60
/prop wl 8
/give all
/avatar max --all
/achievement grant all
```

Relog once after running these so the client refreshes map points, quests, and inventory state.

---

## Quests and Map

| Command | Effect |
|---|---|
| `/quest forcefinish all` | Marks all main quests finished (quest `303` is excluded by our patch so Statues of the Seven remain usable) |
| `/quest list --all` | Lists active quests including hidden quests |
| `/unlock all` | Unlocks all OpenStates, gliders, trace effects, and fetters |
| `/unlock map --force` | Unlocks all waypoints, Statues of the Seven, and area fog including quest-protected points |
| `/statue level <1-8> 10` | Sets Statue of the Seven level to 10 for region `1` through `8` |
| `/statue status` | Inspects the nearest Statue of the Seven state |

---

## Player Properties

| Command | Effect |
|---|---|
| `/prop player_level 60` | Sets Adventure Rank directly to 60 (bypasses ascension caps) |
| `/prop wl 9` | Sets World Level (0-9) |
| `/prop player_hcoin 999999` | Sets Primogems |
| `/prop player_mcoin 999999` | Sets Genesis Crystals |
| `/prop player_scoin 99999999` | Sets Mora |
| `/prop player_resin 2000` | Sets Original Resin |
| `/prop max_stamina 24000` | Sets maximum Stamina to 240 |
| `/prop towerlevel 12` | Unlocks Spiral Abyss up to Floor 12 |
| `/prop bp 50` | Sets Battle Pass level to 50 |
| `/prop godmode on` | Enables God Mode (`off` to disable) |
| `/prop nostamina on` | Enables unlimited stamina |
| `/prop ue on` | Enables unlimited Elemental Burst energy |

---

## Characters, Traveler Elements, and Level 100

| Command | Effect |
|---|---|
| `/avatar max --all` | Maximizes level, ascension, C6, talents, and equipped weapons for all owned characters |
| `/avatar talent all 10 --all` | Sets Normal, Skill, and Burst talents to 10 for all owned characters |
| `/avatar friendship set 10 --all` | Sets Friendship level to 10 for all owned characters |
| `/se <element> 6` | Switches the active Traveler to `<element>` (`anemo`, `geo`, `electro`, `dendro`, `hydro`, `pyro`, `cryo`, `elementless`) with C6 |
| `/give 104300 -n=999` | Grants Masterless Stella Fortuna (required for Lv.95 / Lv.100 extra levels) |
| `/avatar extralevel` | Upgrades the active Lv.90 (promote 6) character to Lv.95; run a second time for Lv.100 |

---

## Weapons, Materials, and Artifacts

| Command | Effect |
|---|---|
| `/give weapons -l=90 -r=5` | Grants one copy of every weapon at Lv.90 Refinement 5 (repeat to duplicate) |
| `/give mats -n=999` | Grants 999 of all materials and foods |
| `/give beyond` | Grants all Miliastra Wonderland / Beyond items |
| `/give 105003 -n=9999` | Grants Sanctifying Essence (10,000 Artifact EXP each) |
| `/give 105002 -n=9999` | Grants Sanctifying Unction (2,500 Artifact EXP each) |
| `/give 105005 -n=999` | Grants Sanctifying Elixir (for Artifact Transmuter) |
| `/give 105006 -n=999` | Grants Dust of Enlightenment (for artifact substat rerolling) |
| `/give 220109 -n=1` | Grants Artifact Transmuter gadget |
| `/give <itemId> -l=20 --main-stat=cd --substat=cr,5 --substat=atk%,2 --substat=er --substat=em` | Crafts a custom +20 artifact (`cr`, `cd`, `atk%`, `hp%`, `def%`, `em`, `er`, `hb`, `pyro%`, `hydro%`, `anemo%`, `electro%`, `dendro%`, `cryo%`, `geo%`, `phys%`) |
| `/clear artifacts -l=20 --rarity=4` | Deletes unequipped, unlocked 1-star to 4-star artifacts |
| `/clear artifacts -l=1 --rarity=5` | Deletes unequipped, unlocked Lv.0 5-star artifacts |
| `/lookup <english name>` | Searches item, character, monster, and gadget IDs |

---

## Achievements and Serenitea Pot

| Command | Effect |
|---|---|
| `/achievement grant all` | Grants all achievements |
| `/teapot setlevel 10` | Sets Serenitea Pot Trust Rank to 10 |
| `/teapot unlockmodule 1` | Unlocks Realm Layout 1 (repeat for 2, 3, 4) |
| `/teapot giveallfurniture 99` | Grants 99 copies of all furnishings |
