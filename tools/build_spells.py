"""Generate shared/data/skills.json (spells) from the Mirage Realms wiki Spells page (fetched 2026-10-26).

Run from the project root:  python -I tools/build_spells.py
Every row is the wiki's: name, incantation, level, mana, cooldown in seconds, effect. Damage is a share of
the caster's base attack (the wiki: "Damage is a % of your base damage"); heals are a share of Magic power.
Shapes follow the wiki's Shapes section. Icons are the extracted Mirage spell icons. Where the wiki is
wrong or silent, the client's spell enum wins: Divine Intervention R3 is "Divinus Ultimus", Flint and Tin
arrows had their words swapped, and the spells the wiki never listed are added from the client.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "shared" / "data" / "skills.json"
TICKS_PER_S = 20
MELEE, RANGED = 1, 4

# id, name, incantation, classes, level, mana, cooldown s, effect, power, range, shape, extra, icon
SPELLS = [
    # Knight
    ("throwing_axe", "Throwing Axe", "Animus", ["knight"], 5, 20, 6, "damage", 0.25, RANGED, "single", {}, "axe-0"),
    ("devastate", "Devastate", "Evasto", ["knight"], 10, 10, 4, "damage", 0.30, MELEE, "single", {"skill_exp": {"melee": 1}}, "spell-devastate"),
    ("execute", "Execute", "Exequor", ["knight"], 15, 50, 15, "damage", 3.00, MELEE, "single", {"execute": 0.2}, "spell-execute"),
    ("devastate_r1", "Devastate R1", "Evasto Fortis", ["knight"], 20, 15, 4, "damage", 0.50, MELEE, "single", {"skill_exp": {"melee": 1}}, "spell-devastate-rank-1"),
    ("whirlwind", "Whirlwind", "Vortice", ["knight"], 25, 50, 30, "damage", 1.00, 0, "adjacent", {}, "spell-whirlwind"),
    ("devastate_r2", "Devastate R2", "Evasto Firmus", ["knight"], 30, 20, 4, "damage", 0.75, MELEE, "single", {"skill_exp": {"melee": 1}}, "spell-devastate-rank-2"),
    ("challenging_throw", "Challenging Throw", "Animus Attentus", ["knight"], 35, 30, 6, "taunt", 0.25, RANGED, "single", {}, "spell-challenging-throw"),
    ("whirlwind_r1", "Whirlwind R1", "Vortice Potens", ["knight"], 40, 75, 30, "damage", 2.00, 0, "adjacent", {}, "spell-whirlwind-rank-1"),
    ("execute_r1", "Execute R1", "Exequor Finalem", ["knight"], 45, 75, 15, "damage", 4.00, MELEE, "single", {"execute": 0.2}, "spell-execute-rank-1"),
    ("whirlwind_r2", "Whirlwind R2", "Vortice Brutus", ["knight"], 50, 100, 30, "damage", 3.00, 0, "adjacent", {}, "spell-whirlwind-rank-2"),
    # Ranger: Volley fires 3 arrows, Scatter Shot one per target hit (max 25)
    ("conjure_wooden_arrows", "Conjure Wooden Arrows", "Partum Ligna Telum", ["ranger"], 5, 15, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "wooden_arrow", "count": 35}}, "spell-conjure-wooden-arrows"),
    ("volley", "Volley", "Plures", ["ranger"], 10, 20, 6, "damage", 0.20, RANGED, "volley", {"arrows": 3}, "spell-volley"),
    ("conjure_stone_arrows", "Conjure Stone Arrows", "Partum Lapis Telum", ["ranger"], 10, 20, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "stone_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-stone-arrows"),
    ("conjure_flint_arrows", "Conjure Flint Arrows", "Partum Silex Telum", ["ranger"], 15, 25, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "flint_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-flint-arrows"),
    ("concussive_shot", "Concussive Shot", "Perturbo", ["ranger"], 15, 50, 15, "distract", 0, RANGED, "single", {"arrows": 1}, "spell-concussive-shot"),
    ("conjure_tin_arrows", "Conjure Tin Arrows", "Partum Stagni Telum", ["ranger"], 20, 30, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "tin_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-tin-arrows"),
    ("headshot", "Headshot", "Exactus", ["ranger"], 20, 50, 15, "damage", 3.00, RANGED, "single", {"execute": 0.2, "arrows": 1}, "spell-headshot"),
    ("volley_r1", "Volley R1", "Plures Fuga", ["ranger"], 25, 30, 6, "damage", 0.40, RANGED, "volley", {"arrows": 3}, "spell-volley-rank-1"),
    ("conjure_iron_arrows", "Conjure Iron Arrows", "Partum Ferrum Telum", ["ranger"], 30, 35, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "iron_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-iron-arrows"),
    ("scatter_shot", "Scatter Shot", "Discedo", ["ranger"], 30, 75, 30, "damage", 1.00, RANGED, "scatter", {"max_targets": 25}, "spell-scatter"),
    ("headshot_r1", "Headshot R1", "Exactus Acredo", ["ranger"], 35, 75, 15, "damage", 4.00, RANGED, "single", {"execute": 0.2, "arrows": 1}, "spell-headshot-rank-1"),
    ("scatter_shot_r1", "Scatter Shot R1", "Discedo Atrox", ["ranger"], 40, 90, 30, "damage", 1.75, RANGED, "scatter", {"max_targets": 25}, "spell-scatter-rank-1"),
    ("volley_r2", "Volley R2", "Plures Velox", ["ranger"], 45, 40, 6, "damage", 0.60, RANGED, "volley", {"arrows": 3}, "spell-volley-rank-2"),
    ("scatter_shot_r2", "Scatter Shot R2", "Discedo Ferox", ["ranger"], 50, 100, 30, "damage", 2.50, RANGED, "scatter", {"max_targets": 25}, "spell-scatter-rank-2"),
    # Mage
    ("elemental_strike", "Elemental Strike", "Incutio", ["mage"], 5, 10, 4, "damage", 0.25, RANGED, "single", {}, "spell-elemental-strike"),
    ("conjure_light_mana_missile", "Conjure Light Mana Missile", "Partum Em Minima", ["mage", "shaman"], 10, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_mana_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-mana-missile"),
    ("mind_games", "Mind Games", "Confundo", ["mage", "shaman"], 10, 50, 15, "distract", 0, RANGED, "single", {}, "spell-mind-games"),
    ("conjure_light_ice_missile", "Conjure Light Ice Missile", "Partum Glacio Minima", ["mage"], 15, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_ice_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-ice-missile"),
    ("conjure_light_fire_missile", "Conjure Light Fire Missile", "Partum Ignis Minima", ["mage"], 20, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_fire_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-fire-missile"),
    ("elemental_strike_r1", "Elemental Strike R1", "Incutio Potius", ["mage"], 20, 15, 4, "damage", 0.50, RANGED, "single", {}, "spell-elemental-strike-rank-1"),
    ("explosion", "Explosion", "Eversio", ["mage"], 25, 75, 30, "damage", 1.00, RANGED, "explosion", {}, "spell-explosion"),
    ("conjure_light_energy_missile", "Conjure Light Energy Missile", "Partum Vis Minima", ["mage"], 25, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_energy_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-energy-missile"),
    ("conjure_light_death_missile", "Conjure Light Death Missile", "Partum Nex Minima", ["mage"], 30, 400, 600, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_death_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-light-death-missile"),
    ("elemental_strike_r2", "Elemental Strike R2", "Incutio Amplius", ["mage"], 30, 20, 4, "damage", 0.75, RANGED, "single", {}, "spell-elemental-strike-rank-2"),
    ("conjure_ice_missile", "Conjure Ice Missile", "Partum Glacio", ["mage"], 35, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "ice_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-ice-missile"),
    ("conjure_fire_missile", "Conjure Fire Missile", "Partum Ignis", ["mage"], 40, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "fire_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-fire-missile"),
    ("explosion_r1", "Explosion R1", "Eversio Plas", ["mage"], 40, 100, 30, "damage", 2.00, RANGED, "explosion", {}, "spell-explosion-rank-1"),
    ("conjure_energy_missile", "Conjure Energy Missile", "Partum Vis", ["mage"], 45, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "energy_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-energy-missile"),
    ("elemental_strike_r3", "Elemental Strike R3", "Incutio Magis", ["mage"], 45, 25, 4, "damage", 1.00, RANGED, "single", {}, "spell-elemental-strike-rank-3"),
    ("conjure_mana_missile", "Conjure Mana Missile", "Partum Em", ["mage", "shaman"], 50, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "mana_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-mana-missile"),
    ("explosion_r2", "Explosion R2", "Eversio Praeter", ["mage"], 50, 125, 30, "damage", 3.00, RANGED, "explosion", {}, "spell-explosion-rank-2"),
    # Shaman: every spell heals
    ("healing_hands", "Healing Hands", "Refectio Infirmis", ["shaman"], 5, 30, 7, "heal", 1.00, RANGED, "single", {}, "spell-healing-hands"),
    ("conjure_light_physical_missile", "Conjure Light Physical Missile", "Partum Petram Minima", ["shaman"], 15, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_physical_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-physical-missile"),
    ("conjure_light_nature_missile", "Conjure Light Nature Missile", "Partum Fel Minima", ["shaman"], 20, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_nature_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-nature-missile"),
    ("healing_hands_r1", "Healing Hands R1", "Refectio", ["shaman"], 20, 60, 7, "heal", 2.00, RANGED, "single", {}, "spell-healing-hands-rank-one"),
    ("conjure_light_holy_missile", "Conjure Light Holy Missile", "Partum Sanctus Minima", ["shaman"], 25, 100, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_holy_missile", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 5}}, "spell-conjure-light-holy-missile"),
    ("divine_intervention", "Divine Intervention", "Divinus", ["shaman"], 25, 120, 15, "heal", 2.00, RANGED, "party", {}, "spell-divine-intervention"),
    ("conjure_light_heal", "Conjure Light Heal", "Partum Sana", ["shaman"], 30, 400, 300, "conjure", 0, 0, "self",
     {"conjure": {"item": "light_heal", "count": 3, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-light-heal-rune"),
    ("healing_hands_r2", "Healing Hands R2", "Refectio Fortis", ["shaman"], 30, 90, 7, "heal", 3.00, RANGED, "single", {}, "spell-healing-hands-rank-two"),
    ("divine_intervention_r1", "Divine Intervention R1", "Divinus Fortis", ["shaman"], 40, 180, 15, "heal", 3.00, RANGED, "party", {}, "spell-divine-intervention-rank-one"),
    ("healing_hands_r3", "Healing Hands R3", "Refectio Infirmo", ["shaman"], 45, 120, 7, "heal", 4.00, RANGED, "single", {}, "spell-healing-hands-rank-three"),
    ("divine_intervention_r2", "Divine Intervention R2", "Divinus Gravis", ["shaman"], 50, 240, 15, "heal", 4.00, RANGED, "party", {}, "spell-divine-intervention-rank-two"),
    ("divine_intervention_r3", "Divine Intervention R3", "Divinus Ultimus", ["shaman"], 70, 300, 15, "heal", 5.00, RANGED, "party", {}, "spell-divine-intervention-rank-three"),
]

# Spells the wiki does not list, from the client's spell enum (name, words, level, mana, cooldown and
# effect text are the client's); the incantation fixes above come from the same table.
SPELLS += [
    ("split_shot", "Split Shot", "Geminus", ["ranger"], 10, 105, 10, "damage", 1.50, RANGED, "scatter", {"max_targets": 2}, "spell-scatter"),
    ("heal", "Heal", "Sano", ["mage"], 10, 75, 10, "heal", 5.00, RANGED, "single", {}, "spell-healing-hands"),
    ("conjure_physical_missile", "Conjure Physical Missile", "Partum Petram", ["shaman"], 35, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "physical_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-physical-missile"),
    ("conjure_nature_missile", "Conjure Nature Missile", "Partum Fel", ["shaman"], 40, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "nature_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-nature-missile"),
    ("conjure_elven_arrows", "Conjure Elven Arrows", "Partum Edhel Telum", ["ranger"], 40, 40, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "elven_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-elven-arrows"),
    ("conjure_holy_missile", "Conjure Holy Missile", "Partum Sanctus", ["shaman"], 45, 200, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "holy_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 10}}, "spell-conjure-holy-missile"),
    ("conjure_pearl_arrows", "Conjure Pearl Arrows", "Partum Baca Telum", ["ranger"], 50, 45, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "pearl_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-pearl-arrows"),
    ("conjure_death_missile", "Conjure Death Missile", "Partum Nex", ["mage"], 55, 800, 600, "conjure", 0, 0, "self",
     {"conjure": {"item": "death_missile", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-death-missile"),
    ("conjure_heal", "Conjure Heal", "Partum Consano", ["shaman"], 55, 800, 300, "conjure", 0, 0, "self",
     {"conjure": {"item": "heal", "count": 2, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-heal-rune"),
    ("conjure_spiked_arrows", "Conjure Spiked Arrows", "Partum Spica Telum", ["ranger"], 60, 50, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "spiked_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-spiked-arrows"),
    ("conjure_mythril_arrows", "Conjure Mythril Arrows", "Partum Mythril Telum", ["ranger"], 70, 55, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "mythril_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-mythril-arrows"),
    ("conjure_diamond_arrows", "Conjure Diamond Arrows", "Partum Adamas Telum", ["ranger"], 80, 60, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "diamond_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-diamond-arrows"),
    ("conjure_royal_arrows", "Conjure Royal Arrows", "Partum Regius Telum", ["ranger"], 90, 65, 60, "conjure", 0, 0, "self",
     {"conjure": {"item": "royal_arrow", "count": 35}, "skill_exp": {"magic": 1}}, "spell-conjure-royal-arrows"),
    ("conjure_heavy_death_missile", "Conjure Heavy Death Missile", "Partum Nex Gravis", ["mage"], 100, 1500, 600, "conjure", 0, 0, "self",
     {"conjure": {"item": "heavy_death_missile", "count": 1, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-heavy-death-missile"),
    ("conjure_heavy_heal", "Conjure Heavy Heal", "Partum Percuro", ["shaman"], 100, 1500, 300, "conjure", 0, 0, "self",
     {"conjure": {"item": "heavy_heal", "count": 1, "blank_rune": True}, "skill_exp": {"magic": 20}}, "spell-conjure-heavy-heal-rune"),
]


def main() -> None:
    spells = {}
    for sid, name, words, classes, level, mana, cooldown, effect, power, reach, shape, extra, icon in SPELLS:
        entry = {
            "name": name, "incantation": words, "classes": classes, "level": level, "mana": mana,
            "cooldown_ticks": cooldown * TICKS_PER_S, "effect": effect, "power": power, "range": reach, "shape": shape, "icon": icon,
        }
        entry.update(extra)
        spells[sid] = entry
    OUT.write_text(json.dumps(spells, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote %d spells to %s" % (len(spells), OUT))


if __name__ == "__main__":
    main()
