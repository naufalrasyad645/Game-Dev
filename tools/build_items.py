"""Generate shared/data/items.json from the Mirage Realms wiki (https://www.miragerealms.co.uk/wiki/).

Run from the project root:  python -I tools/build_items.py
The tables below are copied from the wiki's item category pages (fetched 2026-10-26). Where the wiki
gives no number (durability, unsold items' value, some weights) the value comes from the design spec or a
documented rule below, never from guesswork in the game code. Icons are the extracted Mirage icon names;
wiki file names that differ were matched pixel-for-pixel (all exact).
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "shared" / "data" / "items.json"

COPPER, SILVER, GOLD = 1, 100, 10000

# Bonus modifier pools (wiki "Stats" page and item pages).
COMMON_MODS = ["hp_regen", "mana_regen", "potion_bonus", "leech", "money_find", "thorns", "omni_resist", "fortified", "empowered"]
MODS_HEAVY = ["block"] + COMMON_MODS
MODS_LIGHT = ["crit"] + COMMON_MODS
MODS_MEDIUM = ["accuracy"] + COMMON_MODS
MODS_JEWEL = ["hp_regen", "mana_regen", "money_find", "fortified", "empowered"]

# Shop prices from Emberton's shopkeepers (Fitch, Sam, Char, Marc, Cyntia, Hudson, Arik).
SHOP_PRICES = {
    "Primitive Sword": 6 * SILVER, "Spiked Club": 2 * SILVER, "Training Club": 4 * SILVER, "Wooden Shield": 2 * SILVER,
    "Training Bow": 4 * SILVER, "Wooden Bow": 2 * SILVER, "Primitive Bow": 6 * SILVER, "Warped Staff": 2 * SILVER,
    "Training Staff": 4 * SILVER, "Amber Staff": 6 * SILVER, "Cracked Rod": 2 * SILVER, "Nature Rod": 6 * SILVER,
    "Bandana": 50, "Belted Armour": 1 * SILVER, "Leather Vest": 1 * SILVER, "Ragged Cloak": 1 * SILVER, "Cloth Shirt": 10,
    "Sandals": 25, "Old Gloves": 50,
    "Mana Vial": 1 * SILVER, "Mana Flask": 2 * SILVER, "Mana Bottle": 4 * SILVER, "Mana Flagon": 8 * SILVER,
    "Mana Ewer": 12 * SILVER, "Mana Amphora": 32 * SILVER, "Health Vial": 1 * SILVER, "Health Flask": 2 * SILVER,
    "Health Bottle": 4 * SILVER, "Health Flagon": 8 * SILVER, "Health Ewer": 12 * SILVER, "Health Amphora": 32 * SILVER,
    "Soul Vial": 250, "Soul Flask": 5 * SILVER, "Soul Bottle": 10 * SILVER, "Soul Flagon": 20 * SILVER,
    "Soul Ewer": 40 * SILVER, "Soul Amphora": 80 * SILVER, "Blank Rune": 10,
    "Mead": 50, "Wine": 25, "Water": 10, "Ale": 15,
    "Charm of Fate": 20 * GOLD, "Charm of Loss": 40 * GOLD, "Charm of War": 100 * GOLD,
}
# Marc sells arrows in bundles of 100; Cyntia sells food 6 at a time, 25 copper the lot.
ARROW_BUNDLE_PRICES = {"Wooden Arrow": 10, "Stone Arrow": 25, "Flint Arrow": 50, "Tin Arrow": 1 * SILVER, "Iron Arrow": 150}
FOOD_BUNDLE = ["Apple", "Tomato", "Cherries", "Mushroom", "Carrot", "Grapes", "Egg", "Banana"]

# name, attack, skill requirement, max primary, max secondary, icon  (wiki weapon categories)
SWORDS = [
    ("Primitive Sword", 4, 15, 2, 1, "sword-0"), ("Spiked Sword", 5, 20, 4, 2, "sword-18"), ("Knight Sword", 6, 30, 6, 3, "sword-2"),
    ("Elven Sword", 7, 40, 8, 4, "sword-11"), ("Paladin Sword", 8, 50, 10, 5, "sword-3"), ("Talon", 9, 60, 12, 6, "sword-5"),
    ("Vindicator", 10, 70, 14, 7, "sword-6"), ("Banisher", 11, 80, 16, 8, "sword-8"), ("Midnight", 12, 90, 18, 9, "sword-9"),
    ("Armageddon", 13, 100, 20, 10, "sword-23"),
]
MACES = [
    ("Training Club", 1, 0, 0, 0, "club-0"), ("Spiked Club", 3, 0, 0, 0, "club-1"), ("Iron Sceptre", 4, 15, 2, 1, "club-2"),
    ("Morning Star", 5, 20, 4, 2, "club-10"), ("Heavy Mace", 6, 30, 6, 3, "club-15"), ("Giant Smasher", 7, 40, 8, 4, "club-12"),
    ("Paladin Hammer", 8, 50, 10, 5, "club-13"), ("Hell's Teeth", 9, 60, 12, 6, "club-23"), ("Chaos Mace", 10, 70, 14, 7, "club-28"),
    ("Punisher", 11, 80, 16, 8, "club-16"), ("Justice", 12, 90, 18, 9, "club-24"), ("Mercy", 13, 100, 20, 10, "club-20"),
]
# Axes also carry a defence penalty (wiki column).
AXES = [
    ("Steel Axe", 5, 15, 6, 2, "axe-1", -20), ("Harvest Scythe", 6, 20, 12, 4, "axe-3", -24),
    ("Executioner", 7, 30, 18, 6, "axe-2", -28), ("Imperial Axe", 8, 40, 24, 8, "axe-11", -32),
    ("Forest Axe", 9, 50, 30, 10, "axe-16", -36), ("Warlord Axe", 10, 60, 36, 12, "axe-6", -40),
    ("Ancient Axe", 11, 70, 42, 14, "axe-19", -44), ("Retribution", 12, 80, 48, 16, "axe-9", -48),
    ("Pacifier", 13, 90, 54, 18, "axe-5", -52), ("Nullifier", 14, 100, 60, 20, "axe-10", -56),
]
BOWS = [
    ("Training Bow", 1, 0, 0, 0, "bow-0"), ("Wooden Bow", 3, 0, 0, 0, "bow-1"), ("Primitive Bow", 4, 15, 2, 1, "bow-2"),
    ("Soldier Bow", 5, 20, 4, 2, "bow-3"), ("Elven Bow", 6, 30, 6, 3, "bow-4"), ("Skeletal Bow", 7, 40, 8, 4, "bow-5"),
    ("Orcish Bow", 8, 50, 10, 5, "bow-6"), ("Demon Bow", 9, 60, 12, 6, "bow-7"), ("Pearl Bow", 10, 70, 14, 7, "bow-8"),
    ("Tempest", 11, 80, 16, 8, "bow-9"), ("Ironbark", 12, 90, 18, 9, "bow-10"), ("Silence", 13, 100, 20, 10, "bow-11"),
]
# name, attack, magic req, max primary, max secondary, mana per shot, icon
STAVES = [
    ("Training Staff", 1, 0, 0, 0, 0, "staff-25"), ("Warped Staff", 3, 0, 0, 0, 1, "staff-0"), ("Amber Staff", 4, 15, 2, 1, 2, "staff-7"),
    ("Crystal Staff", 5, 20, 4, 2, 3, "staff-6"), ("Spirit Staff", 6, 30, 6, 3, 4, "staff-16"), ("Fire Staff", 7, 40, 8, 4, 5, "staff-12"),
    ("Golden Staff", 8, 50, 10, 5, 6, "staff-13"), ("Nightmare Staff", 9, 60, 12, 6, 7, "staff-14"), ("Mana Staff", 10, 70, 14, 7, 8, "staff-10"),
    ("Truth", 11, 80, 16, 8, 9, "staff-17"), ("Purity", 12, 90, 18, 9, 10, "staff-21"), ("Creation", 13, 100, 20, 10, 11, "staff-19"),
]
RODS = [
    ("Cracked Rod", 3, 0, 0, 0, 1, "rod-0"), ("Nature Rod", 4, 15, 2, 1, 2, "rod-3"), ("Earth Rod", 5, 20, 4, 2, 3, "rod-4"),
    ("Jungle Rod", 6, 30, 6, 3, 4, "rod-1"), ("Dead Rod", 7, 40, 8, 4, 5, "rod-7"), ("Emerald Rod", 8, 50, 10, 5, 6, "rod-6"),
    ("Life Rod", 9, 60, 12, 6, 7, "rod-5"), ("Holy Rod", 10, 70, 14, 7, 8, "rod-11"), ("Shade", 11, 80, 16, 8, 9, "rod-10"),
    ("Daylight", 12, 90, 18, 9, 10, "rod-9"), ("Peace", 13, 100, 20, 10, 11, "rod-8"),
]
# name, defence requirement, max primary, max secondary, icon  (every shield gives 10% base block)
SHIELDS = [
    ("Wooden Shield", 0, 0, 0, "shield-0"), ("Reinforced Shield", 15, 2, 1, "shield-1"), ("Copper Shield", 20, 4, 2, "shield-2"),
    ("Plate Shield", 30, 6, 3, "shield-3"), ("Soldier Shield", 40, 8, 4, "shield-4"), ("Silver Shield", 50, 10, 5, "shield-5"),
    ("Platinum Shield", 60, 12, 6, "shield-6"), ("Emerald Shield", 70, 14, 7, "shield-7"), ("Granite Shield", 80, 16, 8, "shield-8"),
    ("Golden Shield", 90, 18, 9, "shield-9"), ("Chaos Shield", 100, 20, 10, "shield-10"),
]
# name, magic requirement, max primary, max secondary, icon  (off-hand, primary Magic)
TOMES = [
    ("Novice's Notes", 0, 6, 3, "spellbook-0"), ("Old Spellbook", 15, 8, 4, "spellbook-1"), ("Fire Tome", 20, 10, 5, "spellbook-2"),
    ("Molten Tome", 30, 12, 6, "spellbook-3"), ("Forest Tome", 40, 14, 7, "spellbook-4"), ("Spirit Tome", 50, 16, 8, "spellbook-5"),
    ("Mana Tome", 60, 18, 9, "spellbook-6"), ("Poison Tome", 70, 20, 10, "spellbook-7"), ("Ice Tome", 80, 22, 11, "spellbook-8"),
    ("Thunder Tome", 90, 24, 12, "spellbook-9"), ("Creation Tome", 100, 26, 13, "spellbook-10"),
]
# Armour tiers share one layout: level requirement 5, 10, 20 ... 100; max primary 2..22; max secondary 1..11.
TIER_LEVELS = [5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]
CHEST = {
    "light": (["Ragged Cloak", "Traveller's Gown", "Flaming Cape", "Sulphur Robe", "Nernai Vest", "Caster Robe", "Indigo Cape",
               "Arnisium Vest", "Crystal Cape", "Royal Robe", "Majestic Robe"], [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4], "chest-light-%d"),
    "medium": (["Leather Vest", "Linothorax Chest", "Heroic Cloak", "Tin Armour", "Soldier Armour", "Elven Shirt", "Pearl Armour",
                "Spiked Armour", "Sentinel Armour", "Mythril Armour", "Mirabell Vest"], [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6], "chest-medium-%d"),
    "heavy": (["Belted Armour", "Iron Armour", "Copper Armour", "Plate Armour", "Chain Armour", "Silver Armour", "Platinum Armour",
               "Emerald Armour", "Granite Armour", "Golden Armour", "Chaos Armour"], [1, 2, 2, 3, 4, 5, 6, 7, 8, 9, 10], "chest-heavy-%d"),
}
HELMETS = {
    "light": (["Novice Cap", "Traveller's Hat", "Flaming Hood", "Sulphur Mask", "Nernai Hat", "Wizard Hood", "Indigo Hat",
               "Arnisium Hat", "Crystal Mask", "Royal Hood", "Majestic Hood"], [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4], "helmet-light-%d"),
    "medium": (["Ranger Cap", "Linothorax Helmet", "Heroic Hat", "Tin Helmet", "Soldier Helmet", "Elven Hat", "Pearl Helmet",
                "Spiked Helmet", "Sentinel Helmet", "Mythril Mask", "Mirabell Visage"], [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6], "helmet-medium-%d"),
    "heavy": (["Sturdy Helmet", "Iron Helmet", "Copper Helmet", "Plate Helmet", "Chain Helmet", "Silver Helmet", "Platinum Helmet",
               "Emerald Helmet", "Granite Helmet", "Golden Helmet", "Chaos Helmet"], [1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "helmet-heavy-%d"),
}
GLOVES = {
    "light": (["Ragged Gloves", "Traveller's Gloves", "Flaming Gloves", "Sulphur Gloves", "Nernai Gloves", "Caster Gloves",
               "Indigo Gloves", "Arnisium Gloves", "Crystal Gloves", "Royal Gloves", "Majestic Gloves"], [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4], "gloves-light-%d"),
    "medium": (["Ranger Gloves", "Linothorax Gloves", "Heroic Gloves", "Tin Gloves", "Soldier Gloves", "Elven Gloves", "Pearl Gloves",
                "Spiked Gloves", "Sentinel Gloves", "Mythril Gloves", "Mirabell Gloves"], [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6], "gloves-medium-%d"),
    "heavy": (["Sturdy Gloves", "Iron Gloves", "Copper Gloves", "Plate Gloves", "Chain Gloves", "Silver Gloves", "Platinum Gloves",
               "Emerald Gloves", "Granite Gloves", "Golden Gloves", "Chaos Gloves"], [1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "gloves-heavy-%d"),
}
BOOTS = {
    "light": (["Ragged Shoes", "Traveller's Boots", "Flaming Boots", "Sulphur Shoes", "Nernai Boots", "Caster Boots", "Indigo Sandals",
               "Arnisium Boots", "Crystal Boots", "Royal Boots", "Majestic Boots"], [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4], "boots-light-%d"),
    "medium": (["Steady Boots", "Linothorax Boots", "Heroic Boots", "Tin Boots", "Soldier Boots", "Elven Boots", "Pearl Boots",
                "Spiked Boots", "Sentinel Boots", "Mythril Boots", "Mirabell Boots"], [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6], "boots-medium-%d"),
    "heavy": (["Sturdy Boots", "Iron Boots", "Copper Boots", "Plate Boots", "Chain Boots", "Silver Boots", "Platinum Boots",
               "Emerald Boots", "Granite Boots", "Golden Boots", "Chaos Boots"], [1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "boots-heavy-%d"),
}
MISC_ARMOUR = [("Cloth Shirt", "body", 0, "chest-none-0"), ("Bandana", "head", 1, "helmet-none-0"),
               ("Old Gloves", "hands", 1, "gloves-none-0"), ("Sandals", "feet", 1, "boots-none-0")]
# name, level requirement, max primary, max secondary, icon
RINGS = [
    ("Broken Ring", 0, 2, 1, "ring-none-55"), ("Plain Ring", 5, 4, 2, "ring-none-54"), ("Dragon Ring", 10, 6, 3, "ring-none-1"),
    ("Gold Ring", 20, 8, 4, "ring-none-102"), ("Burning Ring", 30, 10, 5, "ring-none-8"), ("Elven Ring", 40, 12, 6, "ring-none-14"),
    ("Crystal Ring", 50, 14, 7, "ring-none-12"), ("Mana Stone", 60, 16, 8, "ring-none-10"), ("Amber Ring", 70, 18, 9, "ring-none-2"),
    ("Royal Jewel", 80, 20, 10, "ring-none-11"), ("Soul Stone", 90, 22, 11, "ring-none-13"), ("Shadow Band", 100, 24, 12, "ring-none-5"),
    ("Liam's Blessing", 0, 0, 0, "ring-none-3"),
]
NECKLACES = [
    ("Tarnished Necklace", 5, 2, 1, "necklace-none-0"), ("Ancient Necklace", 10, 4, 2, "necklace-none-1"),
    ("Dragon Necklace", 20, 6, 3, "necklace-none-2"), ("Jeweled Necklace", 30, 8, 4, "necklace-none-42"),
    ("Heroic Amulet", 40, 10, 5, "necklace-none-4"), ("Power Amulet", 50, 12, 6, "necklace-none-48"),
    ("Demon Tooth", 60, 14, 7, "necklace-none-3"), ("Hellborn Amulet", 70, 16, 8, "necklace-none-17"),
    ("Holy Necklace", 80, 18, 9, "necklace-none-46"), ("Amulet of Life", 90, 20, 10, "necklace-none-45"),
    ("Infinity Stone", 100, 22, 11, "necklace-none-47"),
]
# name, level, armour, death exp-loss reduction, icon  (consumed on death)
CHARMS = [("Charm of Fate", 10, 1, 0.125, "necklace-none-43"), ("Charm of Loss", 15, 2, 0.25, "necklace-none-49"),
          ("Charm of War", 20, 3, 0.5, "necklace-none-50")]
# name, health, mana, weight, icon
POTIONS = [
    ("Health Vial", 200, 0, 1.0, "potion-12"), ("Health Flask", 350, 0, 1.5, "potion-2"), ("Health Bottle", 500, 0, 2.0, "potion-13"),
    ("Health Flagon", 750, 0, 2.5, "potion-5"), ("Health Ewer", 1000, 0, 3.0, "potion-0"), ("Health Amphora", 1500, 0, 3.5, "potion-4"),
    ("Mana Vial", 0, 200, 1.0, "potion-29"), ("Mana Flask", 0, 350, 1.5, "potion-18"), ("Mana Bottle", 0, 500, 2.0, "potion-30"),
    ("Mana Flagon", 0, 750, 2.5, "potion-21"), ("Mana Ewer", 0, 1000, 3.0, "potion-15"), ("Mana Amphora", 0, 1500, 3.5, "potion-20"),
    ("Weak Potion", 50, 25, 0.5, "potion-42"), ("Soul Vial", 200, 200, 1.0, "potion-47"), ("Soul Flask", 350, 350, 1.5, "potion-37"),
    ("Soul Bottle", 500, 500, 2.0, "potion-48"), ("Soul Flagon", 750, 750, 2.5, "potion-40"), ("Soul Ewer", 1000, 1000, 3.0, "potion-35"),
    ("Soul Amphora", 1500, 1500, 3.5, "potion-39"),
]
DRINKS = [("Mead", "potion-31"), ("Wine", "drunk"), ("Water", "potion-33"), ("Ale", "potion-34")]
# name, nourishment, weight, icon
FOODS = [
    ("Cheese", 2, 0.3, "food-32"), ("Apple", 2, 0.3, "food-0"), ("Carrot", 2, 0.3, "food-47"), ("Banana", 2, 0.3, "food-5"),
    ("Cherries", 2, 0.3, "food-6"), ("Egg", 2, 0.3, "food-34"), ("Grapes", 2, 0.3, "food-50"), ("Tomato", 2, 0.3, "food-49"),
    ("Mushroom", 2, 0.3, "food-52"), ("Candy Cane", 3, 0.1, "food-18"), ("Meat", 5, 1.0, "food-67"), ("Turnip", 7, 0.5, "food-62"),
    ("Biscot", 7, 0.4, "food-16"), ("Tough Meat", 8, 1.5, "food-33"), ("Pie", 30, 1.0, "food-61"), ("Magic Candy", 100, 0.2, "food-26"),
]
# name, distance requirement, bonus distance, icon
ARROWS = [
    ("Wooden Arrow", 0, 0, "ammunition-0"), ("Stone Arrow", 20, 5, "ammunition-1"), ("Flint Arrow", 30, 10, "ammunition-2"),
    ("Tin Arrow", 40, 15, "ammunition-3"), ("Iron Arrow", 50, 20, "ammunition-4"), ("Elven Arrow", 60, 25, "ammunition-5"),
    ("Pearl Arrow", 70, 30, "ammunition-6"), ("Spiked Arrow", 80, 35, "ammunition-7"), ("Mythril Arrow", 90, 40, "ammunition-8"),
    ("Diamond Arrow", 100, 45, "ammunition-9"), ("Royal Arrow", 110, 50, "ammunition-10"), ("Chaos Arrow", 75, 200, "ammunition-11"),
]
# name, element, magic requirement, icon. Power: Light 0.5x attack power (wiki); normal and heavy follow the tier.
RUNES = [
    ("Light Mana Missile", "mana", 25, "rune-0"), ("Mana Missile", "mana", 50, "rune-1"), ("Heavy Mana Missile", "mana", 75, "rune-2"),
    ("Light Ice Missile", "ice", 25, "rune-6"), ("Ice Missile", "ice", 50, "rune-7"), ("Heavy Ice Missile", "ice", 75, "rune-8"),
    ("Light Fire Missile", "fire", 25, "rune-3"), ("Fire Missile", "fire", 50, "rune-4"), ("Heavy Fire Missile", "fire", 75, "rune-5"),
    ("Light Nature Missile", "nature", 25, "rune-12"), ("Nature Missile", "nature", 50, "rune-13"), ("Heavy Nature Missile", "nature", 75, "rune-14"),
    ("Light Energy Missile", "energy", 25, "rune-9"), ("Energy Missile", "energy", 50, "rune-10"), ("Heavy Energy Missile", "energy", 75, "rune-11"),
    ("Light Death Missile", "death", 25, "rune-21"), ("Death Missile", "death", 50, "rune-22"), ("Heavy Death Missile", "death", 75, "rune-23"),
    ("Light Physical Missile", "physical", 25, "rune-26"), ("Physical Missile", "physical", 50, "rune-27"),
    ("Heavy Physical Missile", "physical", 75, "rune-28"),
    ("Light Heal", "heal", 15, "rune-15"), ("Heal", "heal", 30, "rune-16"), ("Heavy Heal", "heal", 70, "rune-17"),
    ("Light Holy Missile", "holy", 25, "rune-18"), ("Holy Missile", "holy", 50, "rune-19"), ("Heavy Holy Missile", "holy", 75, "rune-20"),
]
RUNE_POWER = {"Light": 0.5, "Heavy": 1.5}
MATERIALS = [
    ("Troll Fur", "material-29"), ("Metal Plate", "material-18"), ("Broken Staff", "material-4"), ("Mandible", "material-26"),
    ("Spider Leg", "material-27"), ("Widow Leg", "material-30"), ("Giant Toe", "material-7"), ("Giant Eye", "material-6"),
    ("Ponytail", "material-10"), ("Blue Scales", "material-3"), ("Red Scales", "material-23"), ("Green Goo", "material-11"),
    ("Blue Goo", "material-2"), ("Red Goo", "material-22"), ("Bone", "material-1"), ("Skull", "skull"), ("Branch", "material-0"),
    ("Hoof", "material-14"), ("Blue Tail", "material-17"), ("Blue Ear", "material-16"), ("Red Tail", "material-12"),
    ("Green Leather", "material-21"), ("Minotaur Horn", "material-19"), ("Demon Bone", "material-8"), ("Molten Core", "material-20"),
    ("Giant Horn", "material-9"), ("Ice Shard", "material-15"), ("Razor Claws", "material-13"), ("Cursed Teeth", "material-28"),
    ("Cursed Eye", "material-24"), ("Ectoplasm", "material-31"), ("Blank Rune", "blank-rune"), ("Crab Claw", "material-33"),
    ("Human Ear", "material-34"), ("Wasp Stinger", "material-35"), ("Wasp Wing", "material-36"), ("Chaos Shard", "material-37"),
    ("Chaos Fragments", "material-38"),
]

# Wiki-given weights; the rest follow the nearest listed item of the same kind.
WEIGHTS = {"sword": 20, "mace": 20, "axe": 30, "bow": 20, "staff": 25, "rod": 20, "shield": 25, "tome": 1,
           "light": 10, "medium": 20, "heavy": 35, "head": 5, "hands": 5, "feet": 5, "ring": 0.2, "necklace": 0.5, "charm": 0.5}
# Helmets, gloves and boots weigh less than chest pieces; the wiki lists no number for them.
SMALL_PIECE = {"light": 3, "medium": 5, "heavy": 8}


def item_id(name: str) -> str:
    return name.lower().replace("'", "").replace(" ", "_")


def tier_value(max_secondary: int) -> int:
    """Value of an item no shop sells (the wiki lists none): rises with its tier. Shops pay 30% of it."""
    return 25 * (max_secondary + 1) ** 2


def durability(level: int) -> int:
    """Design spec §7.5 (the wiki has no durability): sturdier with level."""
    return 40 + level * 2


def equip(name, slot, icon, weight, level=0, primary=None, max_primary=0, secondary=None, max_secondary=0, mods=None, **extra):
    entry = {
        "name": name, "category": extra.pop("category", "armour"), "slot": slot, "icon": icon, "weight": weight,
        "level": level, "stamina": max_secondary, "primary": primary or [], "max_primary": max_primary,
        "secondary": secondary or [], "max_secondary": max_secondary, "modifiers": mods or [],
        "durability": durability(max(level, extra.get("skill_req_level", 0))),
        "price": SHOP_PRICES.get(name, tier_value(max_secondary)),
    }
    extra.pop("skill_req_level", None)
    entry.update(extra)
    if name in SHOP_PRICES:
        entry["sold"] = True
    return entry


def build() -> dict:
    items = {}
    for table, kind, skill in ((SWORDS, "sword", "melee"), (MACES, "mace", "melee"), (BOWS, "bow", "distance")):
        for name, attack, req, max_p, max_s, icon in table:
            items[item_id(name)] = equip(
                name, "main_hand", icon, WEIGHTS[kind], category="weapon", weapon=kind, attack=attack,
                skill_req={skill: req}, skill_req_level=req, element="physical", primary=[skill], max_primary=max_p,
                secondary=["spirit", "defence", skill], max_secondary=max_s,
                mods=MODS_MEDIUM if kind == "bow" else MODS_HEAVY, needs_ammo=kind == "bow")
    for name, attack, req, max_p, max_s, icon, penalty in AXES:
        items[item_id(name)] = equip(
            name, "main_hand", icon, WEIGHTS["axe"], category="weapon", weapon="axe", attack=attack, skill_req={"melee": req},
            skill_req_level=req, element="physical", primary=["melee"], max_primary=max_p, secondary=["spirit", "defence", "melee"],
            max_secondary=max_s, mods=MODS_HEAVY, defence_penalty=penalty, two_handed=True)
    for table, kind, element, primary in ((STAVES, "staff", "mana", "magic"), (RODS, "rod", "nature", "stamina")):
        for name, attack, req, max_p, max_s, mana, icon in table:
            items[item_id(name)] = equip(
                name, "main_hand", icon, WEIGHTS[kind], category="weapon", weapon=kind, attack=attack, skill_req={"magic": req},
                skill_req_level=req, element=element, mana_per_shot=mana, primary=[primary], max_primary=max_p,
                secondary=["spirit", "defence", "magic"], max_secondary=max_s, mods=MODS_LIGHT)
    for name, req, max_p, max_s, icon in SHIELDS:
        items[item_id(name)] = equip(
            name, "off_hand", icon, WEIGHTS["shield"], category="shield", skill_req={"defence": req}, skill_req_level=req,
            block=0.10, primary=["defence"], max_primary=max_p, secondary=["spirit", "defence", "melee"], max_secondary=max_s,
            mods=MODS_HEAVY)
    for name, req, max_p, max_s, icon in TOMES:
        items[item_id(name)] = equip(
            name, "off_hand", icon, WEIGHTS["tome"], category="tome", skill_req={"magic": req}, skill_req_level=req,
            primary=["magic"], max_primary=max_p, secondary=["spirit", "defence", "magic"], max_secondary=max_s, mods=MODS_LIGHT)
    for group, slot in ((CHEST, "body"), (HELMETS, "head"), (GLOVES, "hands"), (BOOTS, "feet")):
        for weight_class, (names, armour, icon_fmt) in group.items():
            primary = {"light": "magic", "medium": "distance", "heavy": "melee"}[weight_class]
            mods = {"light": MODS_LIGHT, "medium": MODS_MEDIUM, "heavy": MODS_HEAVY}[weight_class]
            for tier, name in enumerate(names):
                weight = WEIGHTS[weight_class] if slot == "body" else SMALL_PIECE[weight_class]
                items[item_id(name)] = equip(
                    name, slot, icon_fmt % tier, weight, level=TIER_LEVELS[tier], primary=[primary], max_primary=2 * (tier + 1),
                    secondary=["spirit", "defence", primary], max_secondary=tier + 1, mods=mods, armour=armour[tier],
                    armour_class=weight_class)
    for name, slot, armour, icon in MISC_ARMOUR:
        items[item_id(name)] = equip(name, slot, icon, WEIGHTS.get(slot, 5), armour=armour, armour_class="misc")
    for table, slot, kind in ((RINGS, "ring", "ring"), (NECKLACES, "amulet", "necklace")):
        for name, level, max_p, max_s, icon in table:
            items[item_id(name)] = equip(
                name, slot, icon, WEIGHTS[kind], category="jewellery", level=level, primary=["melee", "distance", "magic"],
                max_primary=max_p, secondary=["stamina", "spirit", "defence"], max_secondary=max_s, mods=MODS_JEWEL)
    for name, level, armour, reduction, icon in CHARMS:
        items[item_id(name)] = equip(name, "charm", icon, WEIGHTS["charm"], category="charm", level=level, armour=armour,
                                     exp_loss_reduction=reduction)
        items[item_id(name)]["durability"] = 0
    for name, hp, mana, weight, icon in POTIONS:
        items[item_id(name)] = {"name": name, "category": "consumable", "icon": icon, "weight": weight, "stack": True,
                                "use": {"heal": hp, "mana": mana}, "price": SHOP_PRICES.get(name, 50), "sold": name in SHOP_PRICES}
    for name, icon in DRINKS:
        items[item_id(name)] = {"name": name, "category": "drink", "icon": icon, "weight": 0.5, "stack": True,
                                "use": {"nourish": 1}, "price": SHOP_PRICES[name], "sold": True}
    for name, nourish, weight, icon in FOODS:
        entry = {"name": name, "category": "food", "icon": icon, "weight": weight, "stack": True, "use": {"nourish": nourish},
                 "price": 25 if name in FOOD_BUNDLE else nourish * 5}
        if name in FOOD_BUNDLE:
            entry.update({"sold": True, "bundle": 6})
        items[item_id(name)] = entry
    for name, req, bonus, icon in ARROWS:
        entry = {"name": name, "category": "ammunition", "slot": "off_hand", "icon": icon, "weight": 0.1, "stack": True,
                 "skill_req": {"distance": req}, "bonus_distance": bonus, "price": ARROW_BUNDLE_PRICES.get(name, (bonus + 5) * 4)}
        if name in ARROW_BUNDLE_PRICES:
            entry.update({"sold": True, "bundle": 100})
        items[item_id(name)] = entry
    for name, element, req, icon in RUNES:
        power = RUNE_POWER.get(name.split(" ")[0], 1.0)
        items[item_id(name)] = {"name": name, "category": "rune", "icon": icon, "weight": 1.0, "stack": True,
                                "rune": {"element": element, "magic_req": req, "power": power}, "price": 100 + req * 4}
    for name, icon in MATERIALS:
        items[item_id(name)] = {"name": name, "category": "material", "icon": icon, "weight": 1.0 if name != "Blank Rune" else 0.2,
                                "stack": True, "price": SHOP_PRICES.get(name, 5), "sold": name in SHOP_PRICES}
    items["copper"] = {"name": "Copper", "category": "currency", "icon": "copper", "weight": 0, "price": 1}
    items["sealed_letter"] = {"name": "Sealed Letter", "category": "quest", "icon": "arbitrary-1", "weight": 0.1, "price": 0}
    return items


def main() -> None:
    items = build()
    OUT.write_text(json.dumps(items, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote %d items to %s" % (len(items), OUT))


if __name__ == "__main__":
    main()
