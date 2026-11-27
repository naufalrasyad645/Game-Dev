class_name Constants
## Every tunable number in the game. Sources, in order of authority: the Mirage Realms wiki
## (https://www.miragerealms.co.uk/wiki/), then the design spec §17 where the wiki is silent, then the
## mechanics spec §11. Each group says which. Nothing else may hardcode these.

# --- space (verified against the extracted art; spec §1) ---

## Mirage Realms tiles are 16 px, not the 32 px the spec assumed.
const TILE_SIZE := 16
## The town map. Other maps take their size from shared/data/maps.json.
const MAP_W := 60
const MAP_H := 60
## The canvas is the Mirage desktop client's 1024x768 window (project.godot), full resolution for the
## Mirage menu; wider screens show more of the world (stretch aspect "expand"). At 4x zoom on 16 px tiles
## that is 16 x 12 tiles, and the pixel HUD layers draw at PIXEL_SCALE.
const CAMERA_ZOOM := 4
const VIEW_W := 1024
const VIEW_H := 768
const PIXEL_SCALE := 2

# --- time (spec §1.2, §2) ---

const TICK := 0.05
## Mirage client: a player walks min(2.25 + 0.006 * level, 5) tiles per second and has no run mode;
## a monster walks its wiki speed in tiles per second (Rules.step_ticks, Rules.monster_step_ticks).
const PLAYER_SPEED_BASE := 2.25
const PLAYER_SPEED_PER_LEVEL := 0.006
const PLAYER_SPEED_MAX := 5.0
## A level 1 step: 1 / 2.256 s rounded to ticks (0.45 s).
const BASE_STEP_TICKS := 9
const STEP_TIME := BASE_STEP_TICKS * TICK
const ATTACK_CD_TICKS := 18
const LOCK_ATTACK := 4
const LOCK_CAST := 3
const LOCK_HIT := 2
const LOCK_WARP := 8
const SNAPSHOT_HZ := 10
## Entri per paket snapshot: ~40 B per entri, jadi 24 tetap di bawah MTU ENet (1392 B).
const SNAPSHOT_CHUNK := 24
const CARD_FADE := 0.15
const UNPIN_COOLDOWN := 0.20
const CHAT_BUBBLE_TIME := 4.0
const HINT_FADE_TIME := 10.0
const HINT_FADE_OUT := 1.0
const TORCH_FRAME_TIME := 0.15
const SAVE_INTERVAL := 60.0
## Wiki (Spells): every spell and rune applies a 1 second global cooldown.
const GLOBAL_COOLDOWN_S := 1.0

# --- character (wiki: Vocations, Stats) ---

const START_STAMINA := 5
const START_SPIRIT := 1
const HP_PER_STAMINA := 5
const MP_PER_SPIRIT := 5
## Every 50 Stamina / Spirit adds 1 to health / mana regeneration.
const REGEN_STAT_STEP := 50
## Health and mana regenerate every 5 seconds, only while nourished and outside a safe zone.
const REGEN_INTERVAL_S := 5.0
## An armour enchant's resistance to the enchanter's element. The real percentage is enchanter data on
## Mirage's server ("Adding {0}% {1}"); this value is assumed.
const ENCHANT_RESIST := 0.05
## Enchanting costs half the weapon's skill requirement, or half the armour's level, in material (client).
const ENCHANT_COST_DIV := 2
## PvE combat lasts this long after the last hit given or taken (the real length is server-side; assumed).
const COMBAT_S := 10.0
const SKILLS: Array[String] = ["melee", "distance", "magic", "defence"]
const START_SKILL := 10
const CAP_BASE := 400
const CAP_PER_LEVEL := 10
const NOURISH_MAX := 60
## One point of nourishment lasts one minute.
const NOURISH_POINT_S := 60.0
## Realm time (Mirage CurrentTimeCommand): the server's clock decides day and night. How long a realm day
## lasts is server-side in Mirage; here one realm day is two real hours, starting mid-morning.
const REALM_DAY_S := 7200.0
const REALM_START_HOUR := 10.0
const REALM_SYNC_S := 30.0
## The Mirage client has no level cap (an uncapped Tibia curve); this only keeps the numbers sane.
const LEVEL_CAP := 999
## Wiki (Charms): an innocent player loses 12.5% experience on death; charms reduce it.
const DEATH_XP_PENALTY := 0.125
const DEAD_S := 1.0
const GHOST_S := 3.0
const GHOST_ALPHA := 0.6
const CORPSE_S := 4.0
# Player levels and skills follow the Mirage client's curves (Rules.total_xp, Rules.skill_exp_to_next).
# These only give wiki monsters a display level and quests their reward (spec §4.4).
const MOB_XP_BASE := 6.0
const MOB_XP_EXP := 1.6
const QUEST_XP_BASE := 40.0
const QUEST_XP_EXP := 1.7

# --- combat (wiki: Stats, Spells, PvP; spec §5 for the damage curve) ---

const ELEMENTS: Array[String] = ["physical", "fire", "energy", "nature", "ice", "death", "holy", "mana"]
const CRIT_BASE := 0.10
const CRIT_MULT := 1.5
## Accuracy only affects bow shots; melee and magic never miss.
const ACCURACY_BASE := 0.95
const BLOCK_BASE := 0.0
## Melee reaches the 8 surrounding tiles; distance and magic reach 4 tiles.
const MELEE_RANGE := 1
const RANGED_TILES := 4
const PVP_REDUCTION := 0.15
const PVP_LOW_LEVEL := 50
const PVP_LOW_LEVEL_REDUCTION := 0.25
# The wiki gives no damage formula. Attack power = weapon attack x skill x factor; mitigation follows the
# spec's asymptotic curve, fed by the Defence skill and worn armour.
const ATTACK_SKILL_FACTOR := 0.4
const UNARMED_ATTACK := 1
const MONSTER_ATTACK_FACTOR := 1.0
const MITIGATION_PER_DEFENCE := 0.9
const ARMOUR_WEIGHT := 3.0
const MITIGATION_K := 60.0
const DMG_VARIANCE := Vector2(0.85, 1.15)
const DMG_FLOOR := 1
const PROJECTILE_TICKS_PER_TILE := 1
## Mirage client damage text: rises 30 world px/s from mid-sprite to just above the name tag (21 px),
## holds 0.65 s, then disappears without fading.
const DMG_RISE_PX := 21.0
const DMG_RISE_S := 0.7
const DMG_HOLD_S := 0.65
## Level and skill advances hold 160 px worth of rise time (5.35 s) in the Mirage client.
const ADVANCE_HOLD_S := 5.35
## Corpses lie for 120 s in the Mirage client, then fade out.
const CORPSE_VISUAL_S := 120.0
const CORPSE_FADE_S := 0.3
const LEVEL_RING_S := 0.8
## Execute and Headshot only work on a target below this share of its health (wiki).
const EXECUTE_THRESHOLD := 0.20

# Item bonus modifiers (wiki: Stats).
const MOD_CRIT := 0.02
const MOD_BLOCK := 0.02
const MOD_ACCURACY := 0.05
const MOD_POTION := 0.02
const MOD_LEECH := 0.02
const MOD_MONEY := 0.03
const MOD_THORNS := 0.02
const MOD_OMNI := 0.01
## +HP / +Mana Regen by item level: 5–35 -> 1, 40–75 -> 2, 80+ -> 3.
const MOD_REGEN_BANDS: Array[int] = [40, 80]
## Fortified adds armour by item level (a level 40 helmet gets +4).
const FORTIFIED_LEVEL_DIV := 10

# --- monsters (wiki: Spells "Shapes"; spec §10 for the rest) ---

## Monsters detect players up to 5 tiles away.
const AGGRO_TILES := 5
const LEASH_TILES := 18
const FLEE_HP_PCT := 0.25
## The spec gives no end to fleeing; a bounded flee keeps it from turning into a free full heal.
const FLEE_MAX_S := 3.0
const IDLE_MIN_S := 2.0
const IDLE_MAX_S := 6.0
const WANDER_TILES := 4
const SPAWN_SEARCH_TILES := 3
const MONSTER_SPELL_S := 6.0
## Level difference (monster - player) where the name colour changes: grey/green/white/yellow/red.
const LEVEL_COLOR_STEPS: Array[int] = [-5, -2, 2, 5]

# --- items and inventory ---

const INV_SLOTS := 30
const BANK_SLOTS := 120
## Mirage v0.9 hotkeys: items on 1-8 (slots 0-7), spells on Q E R F and Ctrl+Q/E/R/F (slots 8-15).
const HOTBAR_ITEM_SLOTS := 8
const HOTBAR_SLOTS := 16
## Spec §7.3 stack size; arrows stack far higher (a new Ranger starts with 1000).
const STACK_MAX := 99
const AMMO_STACK_MAX := 1000
const EQUIP_SLOTS := 9
const DURABILITY_PER_HITS := 300
const REPAIR_COPPER_FACTOR := 2
const ITEM_DESPAWN_S := 60.0
## Loot belongs to the player it was dealt to for this long, then anyone may take it.
const LOOT_OWNER_S := 30.0
## A personal loot bag stays on the corpse this long; once emptied it shows as looted this long.
const LOOT_BAG_S := 120.0
const LOOTED_BAG_S := 10.0
## Money: 100 copper make a silver, 100 silver a gold (wiki prices are in copper, silver and gold).
const COPPER_PER_SILVER := 100
const SILVER_PER_GOLD := 100

# --- social and economy (spec §8, §12) ---

const LOCAL_CHAT_TILES := 20
const PARTY_MAX := 6
## Friends and Ignore list sizes (assumption: Mirage sells "50 more Friend slots", so 50 to start).
const FRIENDS_MAX := 50
const IGNORED_MAX := 50
const PARTY_XP_TILES := 20
## Mirage Party pane: 5% bonus experience per other member involved in the kill, up to 25%.
const PARTY_XP_BONUS := 0.05
const PARTY_XP_BONUS_MAX := 0.25
## Open invitations a party may hold (the client only says "Too many open invites"; the number is assumed).
const PARTY_MAX_INVITES := 5
const TRADE_TIMEOUT_S := 10.0
## Mirage Trade window: "You will offer n/10 items".
const TRADE_MAX_ITEMS := 10
const GUILD_TAG_LEN := 4
const SELL_RATE := 0.30
const HEALER_FREE_BELOW := 5
const HEALER_COPPER_PER_LEVEL := 20

# --- proximity cards, camera, chat, net (mechanics spec) ---

## The Mirage client buffers no taps: only a held key keeps walking.
const QUEUE_DEPTH := 0
## Step intents the server holds per player to absorb network jitter (not a player-facing buffer).
const INTENT_QUEUE := 2
const CARD_NEAR := 2
const CARD_FAR := 3
const CARD_BREAK := 4
const AOI_TILES := 24

## The Mirage camera locks onto the player's interpolated position: no smoothing, no deadzone.
const CAM_SMOOTH := 0.0
const CAM_DEADZONE := Vector2.ZERO
## Mirage turns in place with Ctrl + direction, at most once per 100 ms.
const TURN_INTERVAL_MS := 100

const CHAT_LOG_LINES := 6
const CHAT_MAX_CHARS := 80

## Pixelated face source size; the card draws it at 2x and the pinned panel at 4x.
const FACE_SIZE := 32
const CARD_FACE_SCALE := 2
const PANEL_FACE_SCALE := 4

const PORT := 24680
## Browser clients: WebSocket on localhost behind the server's TLS proxy, reached at WS_URL.
const WS_PORT := 24681
const WS_URL := "wss://108-136-201-88.sslip.io/mirage"
const MAX_CLIENTS := 64
## A server accepts an intent this many ticks early to absorb network jitter.
const STEP_TICK_TOLERANCE := 1

## Every duration above, for the R-03 check (each must be a whole number of ticks).
const DURATIONS: Dictionary[String, float] = {
	"STEP_TIME": STEP_TIME,
	"CARD_FADE": CARD_FADE,
	"UNPIN_COOLDOWN": UNPIN_COOLDOWN,
	"CHAT_BUBBLE_TIME": CHAT_BUBBLE_TIME,
	"HINT_FADE_TIME": HINT_FADE_TIME,
	"HINT_FADE_OUT": HINT_FADE_OUT,
	"TORCH_FRAME_TIME": TORCH_FRAME_TIME,
	"SAVE_INTERVAL": SAVE_INTERVAL,
	"SNAPSHOT_INTERVAL": 1.0 / SNAPSHOT_HZ,
	"GLOBAL_COOLDOWN_S": GLOBAL_COOLDOWN_S,
	"REGEN_INTERVAL_S": REGEN_INTERVAL_S,
	"NOURISH_POINT_S": NOURISH_POINT_S,
	"DEAD_S": DEAD_S,
	"GHOST_S": GHOST_S,
	"CORPSE_S": CORPSE_S,
	"DMG_RISE_S": DMG_RISE_S,
	"DMG_HOLD_S": DMG_HOLD_S,
	"ADVANCE_HOLD_S": ADVANCE_HOLD_S,
	"CORPSE_VISUAL_S": CORPSE_VISUAL_S,
	"CORPSE_FADE_S": CORPSE_FADE_S,
	"LEVEL_RING_S": LEVEL_RING_S,
	"FLEE_MAX_S": FLEE_MAX_S,
	"IDLE_MIN_S": IDLE_MIN_S,
	"IDLE_MAX_S": IDLE_MAX_S,
	"MONSTER_SPELL_S": MONSTER_SPELL_S,
	"ITEM_DESPAWN_S": ITEM_DESPAWN_S,
	"LOOT_OWNER_S": LOOT_OWNER_S,
	"LOOT_BAG_S": LOOT_BAG_S,
	"LOOTED_BAG_S": LOOTED_BAG_S,
	"TRADE_TIMEOUT_S": TRADE_TIMEOUT_S,
}


static func ticks(seconds: float) -> int:
	return roundi(seconds / TICK)


static func map_pixels() -> Vector2i:
	return Vector2i(MAP_W, MAP_H) * TILE_SIZE
