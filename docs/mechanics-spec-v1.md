# TEAM INTRO — MECHANICS SPECIFICATION

Version 1.0 — 2026-10-26
Companion to `GDD.md`. Where this and the GDD disagree, **this document wins for
the shipped build**. The GDD may describe more than this document specifies; that
is intentional and it must be labelled as "not implemented".

---

## 0. HOW TO READ THIS

- **Rule IDs (`R-xx`)** are testable. Every rule gets a row in `test-report.md`
  with a pass/fail. This is what the rubric's testing section is asking for.
- **§11 Constants** are the only place numbers live. Nothing hardcoded elsewhere.
- Each mechanic carries a **fidelity tag**:
  - `MATCH` — copy Mirage Realms as exactly as we can determine.
  - `APPROX` — capture the feel; the precise number is ours.
  - `NEW` — our invention, does not exist in Mirage. Must be labelled as such in
    the GDD so nobody thinks we're claiming fidelity we don't have.

---

## 1. WORLD MODEL

| Property | Value |
|---|---|
| Unit of space | one tile |
| Tile size | 32 px — `MATCH`, verify in §11 |
| Map dimensions | 60 x 60 tiles (1920 x 1920 px) |
| Origin | top-left; +x right, +y down |
| Viewport | 640 x 360 px = 20 x 11.25 tiles |
| Logical position | a tile, exactly |

`R-01` An entity's logical position is always exactly one tile. Floating-point
positions exist only for rendering interpolation and are never authoritative.

`R-02` No entity is ever "between" tiles from the perspective of any rule. Only
the renderer sees interpolation.

**Why this matters:** every collision check, every proximity check, and every
network message becomes integer arithmetic. This is the single biggest
simplification in the project.

---

## 2. TIME

| Property | Value | Ticks |
|---|---|---|
| Server tick | 20 Hz (0.05 s) | 1 |
| Walk step duration | 0.25 s | 5 |
| Run step duration | 0.15 s | 3 |
| Snapshot broadcast | 10 Hz | 2 |
| Card fade | 0.15 s | 3 |
| Unpin cooldown | 0.20 s | 4 |

`R-03` Every duration is an integer multiple of the tick. No 0.26s, no 0.13s.

---

## 3. MOVEMENT — `MATCH`

Four directions only. One axis at a time; no diagonal.

**Input:** `move_up/down/left/right` bound to WASD and arrows. `run` bound to
Shift.

**Step cycle:**

1. Read held direction.
2. If idle and a direction is held, attempt a step.
3. If stepping and a direction is held, enqueue it (max depth 2).
4. Validate the target tile (§4).
5. On pass: release origin tile, claim target tile, start interpolation from
   origin to target over the step duration.
6. On fail: do not move. Clear the queue.

`R-04` A step is rejected if the target tile is out of bounds, blocked, or
occupied.

`R-05` A rejected step does not move the entity, but **does** update facing. You
can turn to face a wall.

`R-06` The input queue holds at most 2 directions and is flushed when the entity
becomes idle.

`R-07` Two entities may never occupy the same tile, ever.

`R-08` Facing updates on the same frame the input arrives, before any validation.

**Sprite:** one sheet, 4 rows x 2 columns. Rows are down / left / right / up.
Columns are idle / step. Walk animation alternates column per step, not on a
timer — the animation is driven by movement, so it can never desync.

`R-09` Facing row is chosen from the last non-zero input direction, not from the
movement delta.

---

## 4. COLLISION

Evaluated in this order, short-circuiting on the first hit:

1. Target outside map bounds.
2. TileSet custom data layer `walkable == false`.
3. `Occupancy` has an entry for the target tile.

`R-10` Evaluation short-circuits. Order is fixed.

`R-11` Walkability comes from tile custom data, never from physics bodies. No
`CharacterBody2D`, no `move_and_slide`.

---

## 5. IDENTITY

A start screen lists the three members. The player picks one.

`R-12` On spawn, the local player takes the chosen member's tile and sprite, and
that member's static entity is removed so you do not see yourself twice.

`R-13` The choice is remembered in `user://` so a restart skips the screen during
testing.

---

## 6. PROXIMITY INTERACTION — `NEW` (core mechanic)

This is the mechanic the assignment is actually about. It is ours; Mirage has
name tags and chat bubbles, not cards. Label it `NEW` in the GDD.

```
stateDiagram-v2
    [*] --> IDLE
    IDLE --> NEAR: nearest member within 2 tiles
    NEAR --> IDLE: nearest member beyond 3 tiles (hysteresis)
    NEAR --> PINNED: player presses E
    PINNED --> COOLDOWN: player presses E or Escape
    COOLDOWN --> NEAR: after 0.2 s
```

**NEAR:** the nearest member's card fades in above their head. Card is a small
panel: pixelated face (64x64, drawn at 1x), name, NIM, role.

**PINNED:** pressing E opens a full panel bottom-centre — same face at 4x, name,
NIM, role, and a one-line personal detail. Movement still works while pinned.

`R-14` Distance is **Chebyshev** (tile-space max of |dx|, |dy|), not Euclidean.
Range 2 means a 5x5 square around the player.

`R-15` Hysteresis: enter NEAR at distance <= 2, leave at distance > 3. Prevents
flicker when standing on the boundary.

`R-16` Exactly one card is shown at a time. Nearest wins; ties broken by lowest
`member_id`.

`R-17` Switching target while in NEAR cross-fades — old card fades out over
0.15 s while the new fades in. No hard cut.

`R-18` Card and panel never consume movement input. Only Enter (chat) does.

`R-19` PINNED auto-closes if the player walks beyond distance 4.

`R-20` Card content is face + name + NIM + role. All four are required by the
brief — a card missing any of them fails the assignment.

---

## 7. CAMERA — `APPROX`

Camera2D parented to the player.

| Property | Value |
|---|---|
| `position_smoothing_enabled` | true |
| `position_smoothing_speed` | 8.0 |
| Deadzone | 48 x 32 px |
| Limits | (0,0) to (1920,1920) |
| Pixel snapping | on |

`R-21` The camera never shows outside the map bounds. Set limits; do not clamp
manually.

`R-22` Pixel snapping is on so the tile grid never shimmers. Project setting
`rendering/2d/snap/snap_2d_transforms_to_pixel`.

---

## 8. HUD

- Top-left: `You are <name> (<nim>)`
- Top-right: connection state (`SOLO` / `HOST` / `CLIENT <n>`) and player count
- Bottom-left: control hint, fading after 10 s
- Bottom-centre: the pinned panel when active

`R-23` HUD lives on a `CanvasLayer` so the camera cannot affect it.

---

## 9. CHAT — optional, `APPROX`

- Enter opens the input, Enter sends, Escape cancels.
- Message shows as a bubble above the sender's head for 4 s.
- Also appended to a scrolling log, last 5 lines, bottom-left.

`R-24` While the chat input has focus, movement keys type instead of move.

`R-25` Messages broadcast to every entity within AOI (24 tiles).

---

## 10. SAVE

Server-side, `user://save_<self_id>.json`, when multiplayer exists. Client never
writes its own save.

```json
{ "member_id": "m1", "tile": [30, 30], "facing": [0, 1],
  "created": "2026-10-26T01:00:00", "playtime_s": 0 }
```

`R-26` Save on disconnect and every 60 s.
`R-27` A save with an out-of-bounds tile is repaired to the map spawn point
rather than rejected.

---

## 11. CONSTANTS

All in `shared/constants.gd`. Nothing else may hardcode these.

```gdscript
const TILE_SIZE        := 32
const MAP_W            := 60
const MAP_H            := 60
const TICK             := 0.05
const STEP_TIME        := 0.25
const RUN_TIME         := 0.15
const QUEUE_DEPTH      := 2
const CARD_NEAR        := 2
const CARD_FAR         := 3
const CARD_BREAK       := 4
const AOI_TILES        := 24
const CAM_SMOOTH       := 8.0
const SNAPSHOT_HZ      := 10
```

**Verify `TILE_SIZE` before anything else.** Open any PNG in `mirage-assets/` and
read its width. If the sheets are 16 px, set `TILE_SIZE = 16` and halve the map
to 120x120, or keep 60x60 and accept a smaller world. Everything else is
unaffected because everything reads this constant.

---

## 12. NETWORKING — `APPROX`, stretch goal

Authority model: **server owns tiles, client owns pixels.**

**Client → server, 20 Hz:** `intent(seq, dir, run)`. Never a position.

**Server → client, on change:** `move(id, from_tile, to_tile, start_tick)`.

`R-28` The client predicts its own step immediately and stores it in a buffer
keyed by `seq`.

`R-29` On receiving an authoritative move, the client drops the matching
prediction. If the server's tile differs, the client snaps to the server tile and
replays unacknowledged inputs. A naive snap is acceptable — do not build a full
rollback system in two days.

`R-30` Interest management: `Dictionary` keyed `Vector2i(floor(tile / AOI))`.
Broadcast spawn/despawn diffs to subscribers only.

`R-31` The server validates every intent against the same `Grid.is_walkable()` and
`Occupancy` the client uses. Same code, two processes.

`R-32` If the client and server ever disagree, the server wins, unconditionally,
with no negotiation.

`R-33` Chat and card interactions are client-side for now. Only movement is
authoritative. Do not gold-plate.

---

## 13. MMO SYSTEMS — GDD ONLY, NOT BUILT

Documented so the GDD describes a real MMO. Each entry: shape only.

| System | Shape | Notes |
|---|---|---|
| Combat | Real-time, cooldown-gated, melee/ranged/spell | Attack the tile in front. No turn order. |
| Health / mana | Regen over time, out of combat | Bar under the name tag |
| XP / levels | Curve, level-up restores stats | Store the curve in JSON so it is tunable |
| Stats | STR / DEF / MAG / SPD style | Affects damage and cooldowns |
| Skills | Hotbar of ~8, cooldowns, mana cost | Class-gated |
| Inventory | Fixed grid, stackable consumables | Slot count in constants |
| Equipment | Weapon, armour, trinket; renders over the body sprite | This is the paperdoll |
| Shops | Buy / sell at an NPC, currency from kills and drops | |
| Quests | Kill / fetch, multi-page NPC dialogue | |
| Mobs | Per-map spawn table with respawn timers | Server-owned |
| Death | Respawn at map spawn point, brief XP penalty | No item loss |
| Trade | Two-party window, both must confirm | |
| Party | Shared XP within range, shared loot rolls | |
| Guilds | Optional, skip in the GDD if time is short | |
| Maps | Warp tiles on edges, per-map attributes | Classic Mirage shape |
| Chat channels | Local / global / whisper / party | |

`R-34` Every row above must be marked in the GDD as either "in the slice" or "on
paper only". Never let the reader guess.

---

## 14. EDGE CASES — FEED THE TEST REPORT

Actually try each of these. Log the result. This is the rubric's testing section.

| ID | Case | Expected |
|---|---|---|
| T-01 | Walk into all four map corners | Blocked, never leaves bounds |
| T-02 | Walk into a tree from all four sides | Blocked, facing still updates |
| T-03 | Walk into a member from all four sides | Blocked, card still triggers |
| T-04 | Hold two keys, one then the other | Queue handles it, no double-step |
| T-05 | Hold a key against a wall | Facing updates, no jitter, no queue growth |
| T-06 | Stand exactly 2 tiles away | Card shows |
| T-07 | Stand exactly 3 tiles away | Card hides |
| T-08 | Walk back and forth across the 2/3 boundary | No flicker |
| T-09 | Two members both in range | Nearest only, tie by id |
| T-10 | Pin a card then walk away | Auto-closes at distance 4 |
| T-11 | Pin a card then walk | Movement still works |
| T-12 | Type in chat while holding W | Types, does not move |
| T-13 | Spam E | No state corruption |
| T-14 | Two clients walk into the same tile simultaneously | One wins, one is rejected |
| T-15 | Disconnect and reconnect | Position restored from save |
| T-16 | Delete the save file | Start screen appears, game still works |

---

## 15. WHAT WE ARE NOT DOING

Parked in the Trello backlog so the decision is visible:

Combat · XP · levels · skills · stats · inventory · equipment · shops · quests ·
dialogue trees · multiple maps · warp tiles · mobs · death/respawn · trade ·
party · guilds · day/night · weather · sound beyond a step blip · animation
beyond idle and 4-direction walk · paperdoll.

`R-35` Nothing on that list may be implemented without removing something else
first.
