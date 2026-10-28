# MECHANICS AND DESIGN — FULL SPECIFICATION

Version 1.0 — 2026-10-26
Describes the complete game. The shipped build implements a subset; this document
covers all of it so the design is coherent rather than a fragment.

---

## 1. FOUNDATION

### 1.1 Space

| Property | Value |
|---|---|
| Unit of space | one tile |
| Tile size | 32 px |
| Visible area | 20 x 11.25 tiles (640 x 360 px) |
| Map size | variable, 30 x 30 to 100 x 100 tiles |
| Origin | top-left, +x right, +y down |

**The tile is the only truth.** Every rule — collision, range, aggro, line of
sight, spawn, warp — operates on integer tile coordinates. Floating-point
positions exist purely for rendering interpolation and are never authoritative
for anything. An actor is never "between" tiles as far as any rule is concerned.

This single decision is what makes the rest of the systems cheap. Range checks
become `max(abs(dx), abs(dy))`. Line of sight becomes a Bresenham walk over
integers. Network messages become small integers instead of vectors. Two clients
can never disagree about whether a step was legal, because there is no float
rounding to disagree about.

### 1.2 Time

| Property | Value |
|---|---|
| Simulation tick | 20 Hz (0.05 s) |
| Network broadcast | 10 Hz |
| All durations | integer multiples of the tick |

Everything that takes time is measured in ticks. A step is 6 ticks. An attack
cooldown is 18 ticks. Nothing is measured in milliseconds, so nothing can drift.

### 1.3 Direction

Four directions. No diagonals.

```gdscript
const DIRS := {
    "down":  Vector2i(0, 1),
    "left":  Vector2i(-1, 0),
    "right": Vector2i(1, 0),
    "up":    Vector2i(0, -1),
}
```

Diagonals are deliberately excluded. With 8 directions, a step has a
non-integer length, collision gets ambiguous on corners, and sprite sheets double
in size. With 4, everything stays on the grid.

---

## 2. MOVEMENT

### 2.1 The step cycle

```
IDLE ──held direction──> VALIDATE ──pass──> STEPPING ──timer──> IDLE
                            │
                            └──fail──> IDLE (facing already updated)
```

1. Read held direction.
2. If idle, attempt a step. If stepping, enqueue (depth 2).
3. Validate the target tile.
4. On pass: release the origin tile, claim the target, start interpolation.
5. On fail: no movement. Facing is already updated.

| Rule | Value |
|---|---|
| Walk step duration | 0.30 s (6 ticks) |
| Run step duration | 0.16 s |
| Input queue depth | 2 |
| Facing update timing | on input, before validation |

**Facing updates even when the step fails.** This matters more than it sounds: it
lets a player turn to face a wall, turn to face an attacker, or line up an attack
while pressed against an obstacle. A step rule that only updates facing on
success feels broken.

**The queue is depth 2, not unbounded.** Deeper queues make the character keep
walking after the player releases the key. Two is the point where input feels
responsive without feeling like it has momentum.

### 2.2 Speed

`speed` is a primary stat. It modifies step duration:

```
step_ticks = round(BASE_STEP_TICKS * (1.0 - clamp(speed * 0.004, 0.0, 0.40)))
```

At `speed = 0` a step is 6 ticks. At `speed = 50` it is 5 ticks. At `speed = 100`
it is 4 ticks — the 40% cap. Speed is felt but never absurd.

### 2.3 Action lock

Certain actions briefly lock movement:

| Action | Lock |
|---|---|
| Attack | 4 ticks |
| Cast | 3 ticks |
| Hit reaction | 2 ticks |
| Map transition | 8 ticks |

The lock is short on purpose. A lock you can feel is a lock that gets players
killed.

### 2.4 Collision

Evaluated in fixed order, short-circuiting:

1. Target outside map bounds
2. Tile attribute `blocked`
3. Occupancy — another actor on the target tile

Actors are strictly one-per-tile. Two players can never share a tile; two
monsters can never share a tile.

**Corner rule:** because there are no diagonals, corner-cutting is impossible by
construction. This removes an entire class of collision bug.

### 2.5 Transitions

A tile can carry a `warp` attribute: target map, target tile, plus a direction
the actor must be facing for it to fire.

On a successful step onto a warp tile, the actor is held for 8 ticks, the map is
swapped, and the actor is placed on the destination tile with the corresponding
facing. Edge tiles carrying warps produce seamless map-to-map walking without a
loading screen.

---

## 3. WORLD

### 3.1 Map model

A map is a grid plus metadata plus spawn tables.

| Field | Type |
|---|---|
| `name` | string |
| `width`, `height` | int |
| `music` | asset ref |
| `light` | 0–100, tint applied to the whole map |
| `pvp` | bool |
| `safe` | bool — no combat at all |
| `ground[]` | tile index per cell |
| `fringe[]` | overlay tile per cell, drawn above actors |
| `attribute[]` | per-cell flags (below) |

### 3.2 Tile attributes

| Attribute | Effect |
|---|---|
| `blocked` | Cannot be entered |
| `warp` | Transfers to another map |
| `spawn_npc` | Anchor for a monster spawn |
| `spawn_item` | Anchor for a ground item spawn |
| `safe` | No PvP on this cell |
| `damage` | Deals N damage per second while stood on |
| `heal` | Restores N HP per second while stood on |

Attributes are separate from the visual tile. The same grass graphic can be
walkable in one place and blocked in another, which is how decorative-looking
collision is built without extra art.

### 3.3 Spawn tables

Per map:

```
npc_spawns: [{ npc_id, count, respawn_sec, anchor }]
item_spawns: [{ item_id, count, respawn_sec, anchor }]
```

Spawns pick a free tile within a radius of the anchor. A spawn that cannot find a
free tile retries next tick rather than stacking.

---

## 4. CHARACTER

### 4.1 Classes

| Class | Role | Growth |
|---|---|---|
| Warrior | Melee front line | Strength, Vitality |
| Ranger | Ranged physical | Speed, Strength |
| Mage | Ranged elemental | Magic, Vitality |
| Cleric | Support and sustain | Magic, Vitality |

Each class has its own skill list, stat growth per level, and equipment
restrictions. Equipment restrictions are by class tag, not by stat requirement —
it is clearer to the player.

### 4.2 Primary stats

`strength`, `defence`, `magic`, `speed`, `vitality`.

Base 10 each, 3 points to allocate per level, cap 100 before gear.

### 4.3 Derived stats

```
max_hp    = 40 + vitality * 8 + level * 6
max_mp    = 20 + magic    * 6 + level * 4
attack    = 5 + strength  * 1.5 + weapon_power
mitigation= defence * 0.9 + armour_defence
accuracy  = 60 + speed * 0.5 + weapon_accuracy
evasion   = 40 + speed * 0.7 + gear_evasion
```

Derived stats are recomputed on every change to stats, level or equipment.
Nothing caches them across a change, which removes a whole category of
"stats are stale after equipping" bugs.

### 4.4 Level and progression

Level 1 to 100. Content is tuned for 1–50.

```
xp_to_next(level) = round(80 * level ^ 1.75)
mob_xp(mob_level) = round(6 * mob_level ^ 1.6)
quest_xp(q_level) = round(40 * q_level ^ 1.7)
```

At level 10 a mob gives ~239 XP and the next level needs ~4,497 — about 19 kills.
At level 30 a mob gives ~1,372 and the next level needs ~31,000 — about 23 kills.
The pace stays roughly flat across the range instead of ballooning, which is what
makes a curve feel designed rather than punishing.

**Level up:** full HP and MP restore, 3 stat points, 1 skill point, a visible ring
effect, and a chat announcement within local range.

**No delevelling.** Death costs progress toward the next level, never a level
itself.

### 4.5 Regeneration

Out of combat is defined as 6 seconds since the last attack made or damage taken.

| Resource | Regen |
|---|---|
| HP | 1 per 4 s, plus `vitality / 20` per 4 s |
| MP | 1 per 3 s, plus `magic / 15` per 3 s |

Sitting multiplies both by 2. Standing still multiplies by 1.5. Walking is 1.0.
This gives the world a reason to have chairs.

---

## 5. COMBAT

### 5.1 Model

Real-time, cooldown-gated, no turn order, no initiative. You attack the tile you
are facing.

| Attack type | Behaviour |
|---|---|
| Melee | Instant, targets the facing tile |
| Ranged | Spawns a projectile that travels to the target tile |
| Magic | Instant, targets a tile or an actor within range |

Base attack cooldown 18 ticks. Weapon modifies it, floor of 7 ticks.

### 5.2 Resolution pipeline

See the flowchart above. Order matters and is fixed:

1. Cooldown check
2. Facing tile
3. Line of sight
4. Target presence
5. Hit roll
6. Base damage
7. Defence mitigation
8. Elemental resistance
9. Crit roll
10. Floor of 1
11. Apply
12. Death check

**The floor of 1 happens last.** A fully-mitigated hit still does 1 damage. This
is important: it means defence is never absolute, so a low-level player can
always contribute and a high-defence target is never invulnerable.

### 5.3 Damage

```
raw        = attack + randf_range(0.85, 1.15)
mitigated  = raw * (1.0 - mitigation / (mitigation + 60.0))
resisted   = mitigated * (1.0 - resist[element])
final      = max(1, round(resisted))
```

The mitigation curve is asymptotic. At 60 mitigation you take half damage; at 180
you take a quarter; you never reach zero. This is far better than linear
subtraction, which collapses at low levels and inverts at high ones.

### 5.4 Hit and crit

```
hit_chance = clamp(0.95 - (evasion - accuracy) / 100.0, 0.50, 0.95)
crit_chance = 0.05 + gear_crit
crit_multiplier = 1.75
```

Floors at 50% and ceilings at 95%. Nothing ever misses five times in a row, and
nothing ever becomes unhittable.

### 5.5 Elements

`physical`, `fire`, `frost`, `shock`, `holy`, `shadow`.

Every actor and every piece of gear carries a resistance table, default 0. Mob
resistances are set per mob so a fire mob is punished by frost. Element is a
property of the attack, not the weapon, so a weapon can carry two damage types
where the design calls for it.

### 5.6 Line of sight

A Bresenham walk between actor and target tile. Any `blocked` tile in the path
breaks it.

Ranged projectiles use the same walk for their travel path, moving one tile per
tick, and strike the **first actor** on the path rather than the intended target.
This means you can body-block a shot, which is a genuinely good emergent
behaviour.

### 5.7 Feedback

| Event | Feedback |
|---|---|
| Hit | Damage number rises and fades, target flashes white for 2 frames |
| Crit | Larger number, orange, screen does not shake |
| Miss | `MISS` in grey |
| Blocked by terrain | Small puff on the tile |
| Kill | Target plays a death animation, corpse persists 4 s |

Damage numbers rise 24 px over 0.8 s and fade over the last 0.3 s. They are
rendered above all actors so a busy fight stays readable.

### 5.8 Death

On HP reaching 0:

- Actor enters `dead`, movement locked, corpse sprite shown
- 3 s ghost state, 60% opacity, can walk but not act
- Respawn at the map's spawn point, or the town spawn if the map has one
- Penalty: 5% of current progress toward the next level, never a level
- No item loss, no durability loss

The 3-second ghost exists so death has weight without being a wait. It is also
when the player is expected to read the chat.

---

## 6. SKILLS

Each class has 12 skills across 4 tiers, gated at levels 1, 10, 20, 30.

| Field | Notes |
|---|---|
| `id`, `name`, `icon` | |
| `class`, `tier`, `level_req` | |
| `cost_mp` | |
| `cooldown_ticks` | |
| `range_tiles` | 0 for self, 1 for melee, N for ranged |
| `element` | |
| `power` | Multiplier on `attack` or `magic` |
| `effect` | `damage`, `heal`, `buff`, `debuff`, `summon`, `teleport` |
| `duration_ticks` | for buffs and debuffs |

Skill points: 1 per level, 2 for the first level. Spent at a trainer, or freely
respecced at a trainer for gold.

**Hotbar:** 10 slots, bound 1–0. Skills are dragged from the skill window. Slot 0
is the basic attack and is always filled.

**Cast model:** instant. Cast time was cut in favour of cooldown, because a cast
bar needs an interrupt system and that is a lot of machinery for the payoff.

---

## 7. ITEMS

### 7.1 Categories

`weapon`, `armour`, `trinket`, `consumable`, `material`, `quest`, `container`.

Equipment slots: head, body, legs, feet, hands, main hand, off hand, amulet,
ring. Nine.

### 7.2 Rarity

| Rarity | Colour | Affix count |
|---|---|---|
| Common | grey | 0 |
| Uncommon | green | 1 |
| Rare | blue | 2 |
| Epic | purple | 3 |
| Legendary | orange | 3 + unique effect |

Rarity is a property of the *instance*, not the template, so the same base item
can drop at multiple rarities with different affixes.

### 7.3 Stacking

Consumables, materials and containers stack to 99. Equipment never stacks.
Splitting a stack takes half, rounded down.

### 7.4 Paperdoll

Equipment renders as layers over the body sprite, in fixed order:

```
body → legs → chest → helm → cape → main hand → off hand
```

Every layer is the same 32 x 48 sheet geometry, aligned to the same grid as the
body, with the same 4 rows x 4 columns. A piece of armour is therefore one image
per direction per animation frame, and layering is a straight `Sprite2D` stack
with no runtime maths.

### 7.5 Durability

Gear loses 1 durability per 300 successful hits taken, and 1 per death. At 0 the
item stops contributing stats but stays equipped. Repaired at a smith for
`missing_durability * item_level * 2` gold.

Durability exists to give gold a sink and to give the smith a reason to exist.

---

## 8. ECONOMY

| Source | Sink |
|---|---|
| Mob drops | Shop purchases |
| Quest rewards | Repairs |
| Selling to shops | Trainer skill purchases |
| Selling to players | Respecs |

Shops buy at 30% of sell price, rounded down, floor 1. Sell price is set per item
template.

Shop stock is a list per shop, with an optional restock timer. Player-to-player
trade is a two-party window where both must confirm; the swap is atomic and
times out after 10 s of inactivity.

---

## 9. NPCS

| Type | Behaviour |
|---|---|
| Shop | Opens the buy/sell window |
| Quest giver | Dialogue tree, offers and completes quests |
| Trainer | Learns and respecs skills |
| Healer | Full restore for gold, free below level 5 |
| Banker | Opens bank storage |
| Signpost | Multi-page text, no interaction beyond reading |
| Decorative | Wander animation, no interaction |

Dialogue is a page list with optional choice branches. Pages can have a condition
(quest state, level, item held) so one NPC can serve multiple stages of a quest
without being a different entity.

---

## 10. MONSTERS

See the state diagram above for the full lifecycle.

| Property | Value |
|---|---|
| Aggro radius | 6 tiles |
| Leash radius | 18 tiles |
| Idle before wander | 2–6 s, randomised |
| Flee threshold | 25% HP |
| Respawn | per spawn table, 20–120 s |
| Level display | name colour, grey / green / white / yellow / red |

**Pathing is greedy, not A\*.** The mob steps directly toward the target; if
blocked, it tries the perpendicular axis; if that fails, it skips a tick. This
produces mobs that get stuck on corners occasionally — which reads as characterful
rather than buggy, and saves a day of implementation.

Mobs are invulnerable while returning to spawn, and heal to full on arrival. This
kills the "kite a mob across the map forever" strategy without needing any
anti-kite machinery.

Loot: every mob has a gold range and a loot table of `(item, chance, min, max)`.
Gold always drops; items roll individually. Party members within 20 tiles share
XP, weighted by level, and loot is round-robin by default.

---

## 11. QUESTS

| Type | Completion |
|---|---|
| Kill | N of mob X |
| Collect | N of item X, consumed or not |
| Deliver | Take item to NPC Y |
| Visit | Reach map or tile Z |

States: `unavailable → available → active → complete → turned_in`.

Progress is tracked on the character, not the NPC. Rewards are gold, XP and
optionally an item. The journal is a window listing active quests with progress
counters.

**Quest chains** are ordered lists of quest IDs with prerequisite links. One chain
per region, three quests each. Enough to demonstrate the system without writing
content for a year.

---

## 12. SOCIAL

### 12.1 Chat

| Channel | Scope | Command |
|---|---|---|
| Local | within 20 tiles | default |
| Global | whole server | `/g` |
| Party | party only | `/p` |
| Whisper | one player | `/w name` |
| System | personal | server-sent |

Local messages also render as a bubble above the sender for 4 s. Global does not,
or the screen fills up.

### 12.2 Party

Max 4. Leader invites. Shared XP within 20 tiles, weighted by level. Loot is
round-robin. Party disbands when the last member leaves. Buffs apply party-wide
if the skill is flagged.

### 12.3 Guilds

Name, 4-character tag, three ranks (member, officer, leader). Guild chat channel.
Guild bank if time allows.

---

## 13. PERSISTENCE

| Trigger | Written |
|---|---|
| Logout | everything |
| Every 60 s | everything |
| Level up | everything |
| Quest completion | quest state |
| Trade completion | both inventories |

Saved per character: position and map, stats, level and XP, HP and MP, inventory,
equipment and durability, bank, skills and hotbar, quest log, gold, guild, play
time.

Written by the server. The client never writes a save.

A save with an out-of-bounds position is repaired to the map spawn rather than
rejected, so a bad map edit cannot brick a character.

---

## 14. INTERFACE

### 14.1 Persistent HUD

| Element | Position |
|---|---|
| HP bar | bottom-left |
| MP bar | above HP bar |
| Hotbar, 10 slots | bottom-centre |
| Chat log, last 6 lines | bottom-left, above bars |
| Minimap | top-right |
| Target frame | top-centre |
| Active buffs and debuffs | top-left |
| Party frames | left, below buffs |

### 14.2 Windows

Inventory (30 slots), character sheet, skill list, quest journal, world map,
trade, shop, bank, options.

All windows drag by their title bar, close on Esc, and remember their position
for the session.

### 14.3 Interaction

Left click targets. Right click acts — attack if hostile, talk if friendly, pick
up if an item. Number keys fire hotbar slots. `Tab` cycles nearby targets.

Keyboard-only play is fully supported: everything reachable without a mouse.

---

## 15. PRESENTATION

| Property | Value |
|---|---|
| Tile | 32 x 32 |
| Character sprite | 32 x 48, origin bottom-centre |
| Character sheet | 4 rows (down/left/right/up) x 4 columns |
| Columns | idle, step-left, idle, step-right |
| Camera | follows, deadzone 48 x 32, limits locked to map |
| Palette | 32 colours, warm, hard black outlines |
| Filtering | nearest, no anti-aliasing, no mipmaps |

**Actors are taller than tiles.** A 48 px sprite on a 32 px tile with a
bottom-centre origin means characters overlap the tile above them, which is what
gives a top-down 2D game a sense of depth without any z-sorting machinery — you
just sort actors by `y`.

Sort order: ground, ground items, actors by `y`, fringe tiles, effects, UI.

Walk animation is driven by movement, not by a timer: the frame advances on each
completed step. It therefore can never desync from the movement, and it stops
instantly when the player does.

---

## 16. AUDIO

| Cue | Notes |
|---|---|
| Footstep | randomised pitch ±10% so a run does not sound mechanical |
| Hit / miss / crit | three distinct cues |
| Level up | rising arpeggio |
| Spell cast | per element |
| Coin, UI click, window open | |
| Death | |
| Map music | one loop per region, crossfaded on transition |

Audio is one-shot only, no positional falloff, because the camera is fixed-scale
and distance cues do not read at 20 tiles.

---

## 17. CONSTANTS

Everything above in one place. No magic numbers anywhere else.

```gdscript
# time
const TICK                := 0.05
const BASE_STEP_TICKS     := 6
const RUN_STEP_TICKS      := 3
const ATTACK_CD_TICKS     := 18
const ATTACK_CD_MIN_TICKS := 7
const LOCK_ATTACK         := 4
const LOCK_CAST           := 3
const LOCK_HIT            := 2
const LOCK_WARP           := 8
const OUT_OF_COMBAT_S     := 6.0

# space
const TILE_SIZE           := 32
const SPRITE_W            := 32
const SPRITE_H            := 48
const VIEW_W              := 640
const VIEW_H              := 360

# character
const STAT_BASE           := 10
const STAT_CAP            := 100
const POINTS_PER_LEVEL    := 3
const LEVEL_CAP           := 100
const XP_BASE             := 80
const XP_EXP              := 1.75
const DEATH_XP_PENALTY    := 0.05
const GHOST_S             := 3.0

# combat
const DMG_VARIANCE        := Vector2(0.85, 1.15)
const MITIGATION_K        := 60.0
const HIT_FLOOR           := 0.50
const HIT_CEIL            := 0.95
const CRIT_BASE           := 0.05
const CRIT_MULT           := 1.75
const DMG_FLOOR           := 1

# ai
const AGGRO_TILES         := 6
const LEASH_TILES         := 18
const FLEE_HP_PCT         := 0.25
const IDLE_MIN_S          := 2.0
const IDLE_MAX_S          := 6.0

# inventory
const INV_SLOTS           := 30
const BANK_SLOTS          := 120
const HOTBAR_SLOTS        := 10
const STACK_MAX           := 99
const EQUIP_SLOTS         := 9

# social
const LOCAL_CHAT_TILES    := 20
const PARTY_MAX           := 4
const PARTY_XP_TILES      := 20
const TRADE_TIMEOUT_S     := 10.0

# economy
const SELL_RATE           := 0.30
const DURABILITY_PER_HITS := 300
```
