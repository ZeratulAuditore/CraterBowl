# Line play

Feature-level doc: how this works for players **today** on `main`. Design/implementation detail: [architecture](../design/architecture.md). Open work: GitHub issues labelled `area:line-play` (listed below).

## Summary
Blocking is a sim of body circles plus engagement pairs. A blocker who meets a defender face-on holds him for up to
1.2 s on a run call or 1.8 s on a pass call (#520), dragging most of his movement along. Bot linemen pass-protect or run-block automatically. Humans block by
holding **Grab** (right mouse; it was called the shield until #517). Rushers beat blocks by waiting out the hold or
with a spin or dash. Line Play 2.0 (umbrella #15, design `docs/design/line-play-v2.md` from #516) is replacing the
timed hold with a contact read and a leverage bar; this page says which parts have shipped.

## How it plays

### Bodies
- Every standing athlete is a circle of `BODY_RADIUS` (0.45 yd); overlaps push both apart equally. Grounded
  (diving or recovering) athletes don't collide.

### Engagement rules
- Only the team in possession blocks, only during live play, and never the ball carrier.
- A block forms when the blocker faces the defender (`ENGAGE_FACING_DOT` 0.3) within `ENGAGE_DIST` (1.0 yd), and the
  defender isn't grounded, spinning, already engaged or immune.
- **Face to face (no blocks from behind).** A defender moving faster than 1 yd/s (`ENGAGE_FOE_MOVING`) is blocked
  only if the blocker is ahead of his path: his velocity . the direction to the blocker >= `ENGAGE_FOE_HEADING_DOT`
  (0.2, about 78 deg either side). A standing defender can be blocked from any side. It used his velocity, not his
  `facing`: facing defaults to (0, 1) and a defender who hasn't moved yet faced away from the line. Before this,
  a blocker chasing a defender or running beside him the same way locked on, and the pair slid downfield together
  with the block clip's arms out. In a 108 000-tick all-AI match (63 vs 57 plays): blocks 154 to 135, same-direction
  pairs 12 to 1, from behind 5 to 0; sacks 25 to 29, yards/play -0.69 to -2.01 (single sample, noisy). At 0.0 (beside
  allowed): same-direction pairs 14, yards/play -0.08. The owner play-tested 0.2 and kept it (2026-11-27). `tests/test_blocking.gd`
  `test_no_block_from_behind_or_running_alongside`.
- When those rules say a block forms, the **contact read** (below) decides the hit; only a won or tied read engages.
- While engaged the defender's movement each step is 70% the blocker's and 30% his own (`BLOCK_DRIVE`; 80/20 on a
  run call, see [Run / pass block modes](#run--pass-block-modes-520)).
- The block ends after the mode's hold (1.2 s run, 1.8 s pass), when the blocker can't act or gets the ball, or when either player
  dashes or spins. The defender is then immune for `BLOCK_IMMUNITY` (0.75 s) and the blocker can't re-engage for
  `BLOCKER_BEATEN` (1.5 s).
- All active blocks end when the ball goes dead. Both players leave the push animation during the dead-ball interval.
- Online, each snapshot carries every athlete's block partner, so joiners see engaged pairs push like the host does
  (#432, `tests/visual/remote_block_push_test.gd`).
- Who may block: C and OL any time; skill players only downfield (after a catch or once the carrier is past the LOS);
  after a takeaway anyone on the returning team. A human holding Grab can block from any position.

### Contact read (#518)
The opening hit is a read of both athletes at the engage tick (`LinePlay.read_pair`, `src/sim/line_play.gd`).
- **Height**: in the air (`is_jumping()`) is HIGH, holding **Low** is LOW, else MID. LOW beats MID, MID beats HIGH,
  HIGH beats LOW. Airborne wins over Low held: you can't chop mid-jump.
- **Side**: the athlete's move input across the blocker->rusher axis, in the blocker's frame; under
  `READ_SIDE_DEADZONE` (0.35) it is MIDDLE. A rusher slower than `ENGAGE_FOE_MOVING` (1 yd/s) is always MIDDLE.
- On equal height the rusher wins only by going to a side the blocker isn't on (a set blocker, MIDDLE, loses to a
  rusher who commits to a side); MIDDLE or a mirrored side is a tie.

| Read | Result |
|---|---|
| Blocker wins, rusher HIGH | **Flip**: rusher down `FLIP_DOWN` (1.5 s), no block |
| Blocker wins with LOW | **Chop**: rusher down `CHOP_DOWN` (1.0 s), no block |
| Blocker wins otherwise (HIGH vs a dip) | **Grab**, leverage starts at `READ_WIN_LEVERAGE` (+0.4) |
| Tie | **Grab**, leverage 0 |
| Rusher HIGH over a LOW blocker | **Hurdle**: rusher free with `SHED_BURST` (1.25x speed for 0.5 s) and immunity; blocker down `CHOP_MISS_DOWN` (0.75 s) |
| Rusher wins otherwise | **Slip** (cue "BEAT"): rusher free with the burst and `BLOCK_IMMUNITY`; blocker can't re-block for `BLOCKER_BEATEN` |

- Bots and humans use the same read from their inputs. Bots don't pick heights or sides yet (#521): in a
  72 000-tick all-bot 7v7 (classic, 2026-11-29) 373 reads tied and 26 slipped, nothing else, so bot line play
  still looks like it did.
- The read takes the play call's block mode (#520): on everything but a run call (`ANCHOR`) a LOW blocker reads as
  MID, so chops only happen on run calls.
- The world emits a `read` event (`blocker`, `defender`, `outcome`) and both athletes keep `last_read`
  (`LinePlay.Outcome`), which rides the snapshot in 3 spare athlete-flag bits; the burst timer rides 5 spare bits of
  the team int, so prediction keeps the burst. Neither adds snapshot bytes (#193); `Protocol.VERSION` 18.
- The read sets where the leverage bar starts; the bar is below.

### Leverage bar (#519)
An engaged pair carries `leverage` in [-1, +1] on the defender (`LinePlay.struggle`, every tick of the engagement):
-1 = the rusher sheds, +1 = the blocker pancakes him.
- **Juke**: the rusher's move stick reaches a side of the blocker axis it wasn't on last tick (from the other side or
  from neutral), pushing at least `JUKE_MIN` (0.6) across it. Each juke opens a `MIRROR_WINDOW` (0.2 s).
- **Mirror**: the blocker's stick on the same side (his frame, at least `JUKE_MIN` across) inside the window:
  `+MIRROR_GAIN` (0.25). The window running out unmatched: `-JUKE_GAIN` (0.3). A new juke while a window is still open
  settles the old one as missed first, so flicking faster than the blocker can follow pays.
- **-1, shed**: the usual release (`BLOCK_IMMUNITY` for him, `BLOCKER_BEATEN` for the blocker) plus `SHED_BURST`
  (1.25x speed for 0.5 s). Events `shed` and `leverage_shed`.
- **+1, pancake**: the rusher goes down for `PANCAKE_DOWN_MAX` (2.25 s) if the bar filled within `PANCAKE_FAST_FILL`
  (0.5 s) of the grab, easing to `PANCAKE_DOWN_MIN` (0.75 s) for one that took the whole hold. The block ends and the
  blocker pays no `BLOCKER_BEATEN`: he can pick up the next man. Event `pancake`.
- **Hold timeout** (the mode's hold: 1.2 s run, 1.8 s pass) with neither: a neutral release, as before (no burst). Spin and dash still
  shed at once for a move charge.
- A rusher who never jukes can't be pancaked or shed by the bar; he waits out the hold. Jukes are his risk to take.
  On a run call the bar also drifts +0.15/s toward the pancake (#520), so a run block that just holds on ends at
  +0.18 when the 1.2 s hold runs out; it never pancakes by drift alone.
- Online the host judges the window on its own tick from the inputs it has (host-authoritative). `MIRROR_WINDOW` is
  to be tuned in playtest for ~100 ms RTT. The bar rides the snapshot quantised to 5 bits of the team int
  (`LinePlay.quantize_leverage`, 30 even steps so 0 and +0.4 are exact) for the HUD (#523); the juke and window state
  stay on the host. `Protocol.VERSION` 19.
- Bots don't juke or mirror on purpose yet (#521). In a 72 000-tick all-bot 7v7 (classic, 2026-11-29) 358 grabs gave
  7 pancakes (bot blockers that happened to follow a rusher's cut) and no bar sheds.

### Run / pass block modes (#520)
`World.block_mode()` reads the play call: `DRIVE` on a run call (`is_run_play()`), `ANCHOR` on a pass call and on
kicks, returns (the defense has the ball) and Chaosball. `World._step_blocks` passes it to the read, the hold, the bar
and the pair's movement; the numbers live in `LinePlay` (`hold`, `drive`, `bar_bias`, `slide`) and `tuning.gd`.

| | DRIVE (run call) | ANCHOR (everything else) |
|---|---|---|
| Hold | `DRIVE_HOLD` 1.2 s | `ANCHOR_HOLD` 1.8 s |
| Rusher's step taken from the blocker | `DRIVE_BLOCK_DRIVE` 0.8 | `BLOCK_DRIVE` 0.7 |
| Pair slide along the blocker->rusher axis | rusher driven back `DRIVE_PUSH` 0.6 yd/s | blocker gives ground `ANCHOR_GIVE` 0.3 yd/s to a rusher pushing into him |
| Chop (LOW) | allowed | reads as MID |
| Bar drift | `DRIVE_BAR_BIAS` +0.15/s toward the pancake | none |

- The slide moves both athletes the same amount, so the pair keeps its spacing (a human blocker standing still on a
  run call stays inside the `ENGAGE_DIST` + 0.12 leash). In 0.5 s a run block moves the pair 0.3 yd into the
  defense; a pass block gives up 0.15 yd to a full rush.
- ANCHOR gives ground in proportion to the rusher's stick pushing into the blocker (`-axis . dir`, clamped to
  [0, 1]); a rusher standing still or working sideways moves nobody. Giving ground unconditionally walked passive
  defenders into the passing lane (the scripted lead pass in `tests/game_flow.gd` got broken up). DRIVE always pushes:
  that is the blocker's effort, not the rusher's.
- No wire change: the client already has the play call (`pl`) and `kick_play` (`kp`) in the snapshot, so it derives
  the same mode.
- Bots block the same way they did; they just get the mode's numbers. Bot reads (chop on runs) are #521.
### Animations (#522)
Each result has its own clip on both athletes (`src/game/line_pose.gd`, called from `player.gd`). Clips are
Quaternius UAL ones already in the project, with procedural body tweaks on top; nothing waits on the retarget
pipeline (#388).

| Result | Blocker | Rusher |
|---|---|---|
| Grab (win / tie) | push layer (`Push` upper body), leaning in by the bar | same; the side the bar favours leans in further (up to ~21 deg), the other is stood up |
| Chop | head-first dive at the knees (`Roll` launch held, 0.55 m lower), up through `Crouch_Idle` | upended over him (`Roll` somersault), then prone and up (`Swim_Fwd` hold, `Crouch_Idle`) |
| Hurdle | the same dive, then face down on the turf (prone) for `CHOP_MISS_DOWN` | knees tucked over him (`u2/NinjaJump_Start` / `NinjaJump_Idle`, leaning forward) |
| Flip | scoop and heave (`u2/Sword_Regular_A`) | backflip about the hips, up to 0.8 m high, landing on his back (`u2/Hit_Knockback`), then `u2/LayToIdle` |
| Pancake | drives through him (`u2/Sword_Dash`, pitched forward) | slammed flat on his back (`u2/Hit_Knockback` at 1.7x, a squash on impact), `u2/LayToIdle` up |
| Shed / slip | knocked back on his heels (`u2/Idle_Shield_Break`) | bursts out low (`u2/Shield_Dash`, pitched forward) for the `SHED_BURST` |

- The clip comes from synced state only (`LinePose.kind_of`: `last_read`, `engaged_with`, the knockdown timer,
  `burst_t`, `leverage`, `jump_t`), never from world events, so the host, a joiner (also one who joins mid-play) and
  a replay pick the same clip. A blocker's clip (chop, flip, pancake, beaten) shows while a rusher within 3 yd with
  the same `last_read` shows the matching result. A pancake is a downed rusher whose `last_read` is a grab and whose
  bar is full (+0.9 or more); a shed is a bursting one whose bar is empty.
- Replays record the clip as 4 flag bits (`Replay.F_LINE_SHIFT`, see `replays.md`), so an instant replay or a saved
  replay plays the same clips. The grab lean is live only: the bar isn't recorded, so a replayed grab leans evenly.
- Slip (the read's "BEAT") and the bar's shed use the same pair of clips: both are the rusher bursting free.
- Clips the UAL packs don't have (a real cut block, a rip/swim past the blocker, a body slam) are #537.

### Human blocking (Grab)
- Hold **right mouse** while your team has the ball and you aren't the carrier. You move at `BLOCK_SPEED`
  (2.8 yd/s), can't sprint, and keep your facing (so you can backpedal while squared up).
- Without Grab a human never starts a block. "Human" means the athlete's input carries the explicit
  `World.HUMAN` flag that `main.gd` sets for the local player and every joined peer (#62); bots auto-engage. Releasing it drops the block, and so does drifting more than
  about 1.12 yd (`ENGAGE_DIST` + 0.12) from the defender.
- Gamepad: hold **LT** to grab (#517). The sim input key is still `block`.
- **Low** (hold **C**, gamepad **LB**, rebindable) is carried from the local player and every joined peer into the
  World inputs as `low` (#517). It is the LOW height in the contact read (#518): chop as a blocker, dip as a rusher.
- Look: a lineman (or set LB/CB/S before the snap) holding Grab or set in his stance crouches (`Crouch_Idle`);
  holding Grab, his hands are up and out (the push layer), and engaged he keeps pushing. The `u2/Idle_Shield`
  stop-sign arm (#427, #517) and the translucent blue shield disc (#526) are gone.

### Pass protection (bots)
- Each bot C/OL targets the nearest standing defender within `PROTECTION_RANGE` (8 yd), moves to a spot 0.9 yd in
  front of him toward the ball carrier, and faces him. Pre-snap art draws a grey line from each blocker to that target.

### Run blocking (bots)
- On a run call each C/OL is assigned, at the snap, the defender closest to a landmark shaded `RUN_BLOCK_LANE_WEIGHT`
  (55%) from the blocker toward the called lane, within 8 yd, one defender per blocker. Pre-snap art shows these pairs.
- Custom plays give each C/OL his own job instead: pass protect, drive (straight, left, right) or pull left/right
  (step back, run behind the line to the hole, lead-block through it). See [playbooks.md](playbooks.md#what-custom-jobs-do-on-the-field).

### Blocking zone (#253)
- C and OL may not be more than 5 yd (`BLOCK_ZONE_DEPTH`) past the line when a pass is thrown, or it's
  illegal man downfield: 10 yd and the down is replayed ([rules.md](rules.md#penalties-srcsimpenaltiesgd)).
  A human lineman can go anywhere, but going too deep before the throw draws the flag.
- Bot C/OL respect the zone while it's active (`World.blocking_zone_active()`: until a pass or until the ball is
  carried past the line). Within `AI_BLOCK_ZONE_MARGIN` (1 yd) of its edge they stop moving downfield, even to
  follow a defender they were blocking, and they step back if a collision shoves them past it.

### Pass rush
- DL bots (and the LB on blitz calls) sprint at the ball carrier, leading him by up to 0.6 s, and dive within
  `AI_DIVE_RANGE` (2.0 yd).
- A human rusher can wait out the hold (1.2 s on a run, 1.8 s on a pass), or spend a move charge: **Q/E** spin or **R** dash both break the block,
  and a spinning player can't be engaged. See [movement.md](movement.md).
- A bot QB drifts away from any rusher within 4 yd (never past the LOS) and throws early under `AI_QB_PRESSURE` (3 yd).

## Design decisions
- Sim circles plus engagement pairs over Godot physics (non-deterministic).
- **Decision reversed (#518):** this page used to pick engagement pairs "over a rock-paper-scissors minigame". Line
  Play 2.0 keeps the pairs and adds the contact read on top. The read is resolved from live inputs at contact
  (height from Low / jumping, side from the move stick), not a blind pre-snap pick, which was the worry; a rusher
  standing still reads MIDDLE, so the side game needs commitment. A pre-snap 3x3 call was rejected as a blind guess.
- The read outcome is stored on both athletes (`last_read`) rather than on the pair, because chop, flip, hurdle and
  slip never form a pair; the cue (#523) can pop over either athlete.
- A timed shed plus immunity makes a block buy a fixed, readable amount of time.
- The world clears engagement pairs as it enters DEAD, so every play-ending path releases them before
  the ruling reaches the view. This cleanup does not award a shed.
- The beaten-blocker cooldown is longer than the defender's immunity because a lone C could re-block one LB forever.
- Receivers don't auto-block during a pass play, so they run routes instead of locking onto the nearest defender.
- Bot linemen hold the zone edge in `AI.think` after every other decision (`_respect_blocking_zone`) rather than inside
  `protect`/`approach_block`, so one clamp covers pass protection, run blocking and holding a block.
- Human Grab (then "shield") and spin/dash shedding came with the live-controls rework (commit `ec09b1e`); before that blocking was
  automatic for everyone.

## Code and tests
- `src/sim/world.gd` — `_can_block`, `_can_be_blocked`, `_step_blocks`, `_release_block`, `block_mode` (#520), `_resolve_collisions`,
  `protection_target`, `run_block_assignments`, `evade`.
- `src/sim/player_motion.gd` — Grab speed and frozen facing. `src/sim/athlete.gd` — `blocking`, engagement fields.
- `src/sim/line_play.gd` — contact read (`height`, `side`, `read`, `read_pair`, `apply`; #518) and leverage bar (`stick_side`, `struggle`, `finish`, `pancake_down`, `quantize_leverage`; #519), block modes (`mode_for`, `hold`, `drive`, `bar_bias`, `slide`; #520). Constants in `src/sim/tuning.gd`.
- `src/sim/ai.gd` — `_respect_blocking_zone` (#253). `src/sim/ai_steer.gd` — `protect`, `approach_block`, `pursue`, `qb_pocket`.
- `src/game/line_pose.gd` — the result clips (#522): `kind_of` from synced state, `play`, `apply_body`; `player.gd` calls in.
- `src/game/main.gd` — Grab (right mouse / LT) and Low (C / LB) input, `World.HUMAN` flag on local and peer inputs, protection/run-block art.
- Tests: `tests/test_blocking.gd`, `tests/test_live_controls.gd` (Grab, spin shed), `tests/test_line_play.gd` (contact read table + each outcome, leverage bar: pancake, shed, timeout, spin/dash; block modes: `block_mode` per call, the mode table, hold, push/give, drive, chop, bar drift), `tests/test_line_pose.gd` (each result's clip kind on both sides, joiner and replay copies, distinct clips), `tests/visual/line_play_clips_test.gd` (a capture per result), `tests/test_low_input.gd` (`low` on the wire), `tests/test_controls.gd` (keys, pad map), `tests/test_run_game.gd`
  (run-block targets), `tests/test_training.gd` (blocking station), `tests/visual/peer_human_block_test.gd`
  (host flags a joined peer's lineman as human), `tests/test_penalties.gd` (bot linemen stay inside the blocking zone).

## Open issues
- #15 Line Play 2.0 umbrella: #521 bot reads, #522 animations, #523 HUD, cue and training
