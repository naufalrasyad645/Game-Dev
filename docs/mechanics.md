# Team Intro — Mechanics Specification (v1.0) and Implementation Status

The specification below is the team's mechanics spec (2026-10-26). Where it and `GDD.md` disagree,
**this document wins for the shipped build**. The second half records how each rule is implemented
and tested, and where the spec had to be interpreted.

## Fidelity tags

| Mechanic | Tag | Notes |
|---|---|---|
| Tile-stepped 4-way movement, one entity per tile | `MATCH` | Mirage-lineage engines move one tile per step |
| Tile size | `MATCH` | Measured from the extracted PNGs: **16 px** (spec guessed 32) |
| Character sprites, 4 directions, idle + step | `MATCH` | Real Mirage Realms strips, frame order verified by pixel comparison |
| Walk speed | `MATCH` | Decompiled client: min(2.25 + 0.006 × level, 5) tiles/s (0.45 s a tile at level 1); no run mode; monsters walk their wiki speed in tiles/s |
| Walk animation | `MATCH` | Frame picked from step progress like the client (11-frame N/S: second pose to half way; E/W: pose at 20–80%; 15-frame: 0.1–0.4 / 0.6–0.9; insects loop at 0.1 s) |
| Input | `MATCH` | Hold to walk, taps not buffered, Ctrl + direction turns in place (≥ 100 ms apart) |
| Camera | `MATCH` | Hard lock on the player, no smoothing or deadzone, clamped to the area |
| Damage text, corpses | `MATCH` | Red hits (crit bigger), green heals; rise 30 px/s, hold 0.65 s, no fade; corpses lie 120 s; no hit flash or lunge |
| Chat bubbles + log | `APPROX` | Mirage has chat; layout is ours |
| Networking (ENet, intents, AOI buckets) | `APPROX` | Mirage's own protocol is a custom Java NIO binary protocol; not replicated |
| Proximity member cards (IDLE/NEAR/PINNED/COOLDOWN) | `NEW` | Our invention for the assignment; Mirage has name tags, not cards |
| Pixelated face, name, NIM, role | `NEW` | Required by the course brief |

## Constants (§11)

All in `shared/constants.gd`. `TILE_SIZE = 16` (verified), map 60×60, viewport 640×360 with
`CAMERA_ZOOM = 2` so the view is exactly the spec's 20 × 11.25 tiles. Every duration is a whole
number of 0.05 s ticks (checked by the test suite, R-03).

## Rule status

| Rule | Implementation | Test |
|---|---|---|
| R-01 logical position is one tile | `Actor.cell` is a `Vector2i`; set at step start | Auto |
| R-02 interpolation is render-only | `Actor._advance` lerps `position`; rules read `cell` only | Auto |
| R-03 durations are tick multiples | `Constants.DURATIONS` | Auto |
| R-04 refuse out of bounds / blocked / occupied | `Grid.check_step` | Auto |
| R-05 refused step still turns | `Player._attempt` faces before asking | Auto |
| R-06 queue ≤ 2, flushed when idle | `Player._queue`, `_on_step_finished` | Auto |
| R-07 never two entities per tile | `Occupancy.place` refuses | Auto |
| R-08 facing updates on the input frame | `Player._on_direction_pressed` (see interpretation 1) | Auto (R-05 path) |
| R-09 facing from last non-zero input | `Player.held_direction()` | Auto |
| R-10 fixed short-circuit order | bounds → walkable → occupancy in `Grid.check_step` | Auto |
| R-11 walkability from tile custom data | `Grid.load_from_layers`; no physics bodies anywhere | Auto |
| R-12 player takes the member's tile; member removed | `main._start_solo`, `Net._server_join` | Auto |
| R-13 pick remembered in `user://` | `Session.remember_choice` / `recall_choice`, `user://session.json` | Auto |
| R-14 Chebyshev distance | `Grid.chebyshev`, `Proximity._distance` | Auto |
| R-15 hysteresis 2 / 3 | `Proximity._update_near` | Auto |
| R-16 one card, nearest wins, tie → lowest id | `Proximity._closer` | Auto |
| R-17 cross-fade | `Overlay.show_card` with two cards | Screenshot |
| R-18 cards never consume movement | Overlay/panel use `MOUSE_FILTER_IGNORE`; only chat disables input | Manual |
| R-19 pinned auto-closes beyond 4 | `Proximity.update` (PINNED) | Auto |
| R-20 card = face + name + NIM + role | `client/ui/card.tscn` | Auto |
| R-21 camera limits | `main._setup_camera` | Auto |
| R-22 pixel snapping on | `project.godot` | Auto |
| R-23 HUD on a CanvasLayer | `main.tscn` `UI` layer | Auto |
| R-24 chat focus blocks movement | `main._unhandled_input`, `Hud.close_chat` | Auto |
| R-25 chat to everyone within AOI | `Net._relay_chat` (Chebyshev ≤ 24) | Manual |
| R-26 save on disconnect and every 60 s | `Net._save_peer`, `Net._server_tick`, `main._save_solo` | Multi-instance run (T-15) |
| R-27 bad saved tile repaired to spawn | `SaveStore.repaired_tile` | Auto |
| R-28 client predicts, buffers by seq | `Net.predict_step`, `_pending` | Multi-instance run |
| R-29 snap + replay on disagreement | `Net._ack` | Multi-instance run |
| R-30 AOI buckets `floor(tile / 24)`, diffs only | `Net.bucket_of`, `_refresh_views_around` | Auto (bucket maths) |
| R-31 server uses the same Grid/Occupancy | `Net._process_peer` → `Grid.resolve_step` | Code review |
| R-32 server always wins | `Net._ack`, `_snapshot` | Multi-instance run |
| R-33 only movement is authoritative | chat relayed, cards client-side | Code review |
| R-34 MMO systems labelled | `GDD.md` §8 table | Doc |
| R-35 nothing from §15 built | — | Doc |

## Interpretations (where the spec contradicts itself)

1. **R-08 vs. queued input.** "Facing updates on the same frame the input arrives" would make the
   sprite turn while still sliding the old way. Implemented: when idle, facing changes on the input
   frame (before validation); a direction pressed mid-step is queued and turns the player on the frame
   it is taken from the queue.
2. **T-07 vs. R-15.** T-07 says a member exactly 3 tiles away hides the card; R-15 says leave only
   beyond 3. Implemented R-15: approaching from afar, 3 tiles shows nothing (enter needs ≤ 2); walking
   out from 2 to 3 keeps the card.
3. **T-10 vs. R-19.** T-10 says auto-close "at distance 4"; R-19 says "beyond distance 4".
   Implemented R-19: still pinned at 4, closes at 5.
4. **Pinned card.** While PINNED the small card is hidden and the bottom panel shows the same member;
   it comes back on unpin. Keeps the player sprite visible.
5. **Intent rate.** Intents are batched and sent once per tick (20 Hz). A held key sends at most one
   intent per step, plus one per tick while pushing against a wall.

## Original specification

The full v1.0 text (sections 0–15) is kept unchanged in [mechanics-spec-v1.md](mechanics-spec-v1.md).
