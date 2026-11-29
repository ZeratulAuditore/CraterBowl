# Playbooks

Feature-level doc: how this works for players **today** on `main`. Design/implementation detail:
[architecture](../design/architecture.md), wire format: [netcode](../design/netcode.md). Open work: GitHub
issues labelled `area:offense` / `area:defense` that mention playbooks (listed below).

## Summary
Players draw their own offensive and defensive playbooks for 3v3, 5v5 or 7v7 in the main menu
(**PLAYBOOKS**), pick one per side before a match (or keep **Default**), and call plays in a match from the
play-call menu. That menu shows the formation, play-type tabs and a chalkboard diagram of every play. The
default playbook is the built-in plays ([offense](offense.md#play-calling-pre-snap), [defense](defense.md#calling-a-defense)).

## How it plays

### The editor (menu → PLAYBOOKS)
- **New playbook:** pick a size (3v3, 5v5, 7v7), then **OFFENSE** or **DEFENSE**. A new playbook starts as an
  editable copy of the default plays: the six passes (plus the two runs when the size has a back), or the nine
  defensive calls, converted to explicit per-player jobs that behave like the built-in calls
  (`tests/test_playbook.gd test_new_defense_book_matches_the_built_in_calls`).
- Up to `Playbook.MAX_PLAYS` (16) plays per playbook. Each has a name (up to 18 characters). **+ PASS / + RUN**
  (defense: **+ CALL**) add a play, **COPY** duplicates it, **DEL** removes it. **Delete** removes the playbook.
- The board shows the playbook's size lined up, offense at the bottom attacking up, the other side ghosted.
  Click a player to select him (he turns green and the row below the board shows his job).
- **Offense, per play:** pass or run, and the formation (Balanced or Twins Right).
  - **Receivers** (WR L, WR R, and the RB on a pass): pick a library route (GO, SLANT, OUT, IN, CURL, POST,
    CORNER, FLAT, WHEEL), or click the board to draw one: each click adds a point (up to 6), right-click removes
    the last. Clicking on a library route turns it into points you can extend. **Clear** leaves him without a route
    (he runs straight downfield).
  - **The back on a run:** click to draw his path (points from the middle of the line), and choose **Handoff** or
    **Pitch**.
  - **C / LG / RG (5v5 and 7v7):** Pass protect, Drive block (the man over him), Drive left, Drive right,
    Pull left, Pull right.
- **Defense, per player:** Rush, Man (on WR L, WR R or RB), Zone (click the board to place the spot) or QB spy.
- Every change saves at once to `user://playbooks.cfg`.

### Picking playbooks before a match
- **VS BOTS** and **ONLINE** show **Offense playbook** and **Defense playbook** pickers for the selected size:
  **Default** plus your playbooks of that size. The pick is saved per side and size (`settings.cfg`
  `playbooks/pick`, e.g. `offense7`), so the home screen's PLAY button uses it too. Chaosball has no play calls
  and hides the pickers.

### The play-call menu (in a match)
- Opens pre-snap (top right; **Q** toggles it), as before: title, your playbook's name, then
  - **Offense:** the formation (the QB picks it) and **ALL / PASS / RUN** tabs.
  - **Defense:** **ALL / MAN / ZONE / BLITZ** tabs (a custom call with a rusher off the line counts as blitz,
    any man job as man, else zone).
- Cards, five across and two rows a page (◀ ▶ when there are more): each shows a diagram of the play drawn
  from the alignment (routes, run path, block and pull lines; zones, man lines, rush arrows) and its name. Click
  a card to call it; the called card is cyan. **Repeat last** and **Flip play** (offense) are always on the page.
- Custom plays show under their own formation; default plays fit every formation. Calling a custom play lines the
  offense up in its formation.
- With a custom playbook picked, the team's play caller (roster slot 0: the QB on offense, the LB on defense)
  opens each down on that playbook's first play, so it runs even if nobody opens the menu. Without one, the
  situational default call stays (Mesh / Slants / Deep Shot, `DefensivePlaybook.suggest()`).
- Flip play mirrors drawn routes point by point and swaps left/right block jobs; library routes swap sides as
  before. A receiver's route dropdown still overrides his route with a library route.

### What custom jobs do on the field
- **Drawn routes:** bot receivers run the points in order, then keep the last direction (a route that ends
  coming back settles, like CURL). The bot QB reads and leads them like any route.
- **Drive blocks:** at the snap each driving lineman takes the defender nearest a landmark over him (or 3 yd to
  that side), within `PROTECTION_RANGE` (8 yd), one defender per blocker. Drive left/right only take a man on
  that side, never one across the formation.
- **Pulls:** the lineman steps back, runs behind the line to the hole (the called lane on a run toward his pull
  side, else 6 yd over), turns up into it (`Playbook.pull_points`), then lead-blocks the nearest defender.
- **Pitch:** the QB (G, or the bot QB as soon as he has the ball) tosses it to the back within `PITCH_REACH`
  (7 yd) if the back is level with or behind him: a pitch never goes forward. It flies like the snap for
  `PITCH_TIME` (0.3 s), homing on the back, and counts as a handoff for stats. A bot back waits for it level with
  the QB toward the lane, then runs the path. A handoff keeps `HANDOFF_REACH` (1.6 yd).
- **Defense:** rush and QB spy (shadow the QB 6 yd off, attack when he runs or holds it 3.5 s) work for any
  player, DL included; zone players drop to the spot (deep from 14 yd past the line); man defenders trail the
  receiver drawn for them. A defender with no job in the call gets a default (CB: man on his side's WR; S: deep
  zone; DL: rush; LB: spy).
- Bots always use the default playbook.

## Design decisions
- **A play is per roster slot** (`Roster.PAIRS` index): one playbook works at its own size, and a 7v7 playbook's
  OL jobs are simply ignored in 5v5. The pick is per size so the menu never offers plays drawn for players that
  aren't on the field.
- **Built-in plays keep their name-based actions** (`play`, `defense`), so recordings, tests and older code paths
  are untouched. Custom plays go over the wire whole (`cplay` / `cdefense`), validated field by field
  (`Playbook.sanitize_play`); the host never needs anyone's playbook file.
- **Custom calls don't ride snapshots.** The first version put the call in every pre-snap snapshot; a 7v7 pre-snap
  snapshot is already 1392 of its 1400-byte budget and the calls added up to 940 bytes. Now the host sends a call
  once, as a reliable `custom_call` event, and the snapshot's `pl`/`dc` say `"*"` (smaller than any built-in
  name). A client that joined after the call shows the play's name as "Custom play" and no drawn-route art until
  the next call.
- **The pitch reuses the snap's flight** (`World._step_snap`) instead of a lateral pass: a thrown ball would be
  catchable by defenders, droppable, and counted as a pass. A pitch can't be intercepted or fumbled in the air.
- **The menu stays top right and two rows tall** so it never covers the line (the HUD test pins it to the top 45%
  of the screen); tabs and pages handle long playbooks. Diagrams draw from alignments, not live positions, so
  cards only redraw when the plays, the tab or the formation change.
- **Pre-selecting the playbook's first play is done by one player per team** (slot 0) so two teammates' clients
  never race. Not done for bots or when no custom playbook is picked.

## Code and tests
- `src/sim/playbook.gd` — the data model, validation, defaults as data, pull geometry.
- `src/sim/world.gd` — `call_custom_play`, `call_custom_defense`, `slot_of`, `block_of`, `pull_path`,
  `is_pitch`, `alignment`, custom-aware `run_block_assignments`, `man_assignments`, `defense_assignment`,
  `flip_play`, `recall_call`, `handoff` (pitch), `emit_custom_call`.
- `src/sim/ai.gd` — pulls (`_pull`), the pitch back, spies (`_spy`), custom DL jobs. `src/sim/routes.gd` — routes
  and run paths as names or points.
- `src/net/protocol.gd` — `cplay`/`cdefense` actions, the `"*"` marker, `receive_custom_call`.
- `src/ui/playbook_editor.gd` — the editor and the pre-match pickers. `src/ui/playbook_store.gd` — save/load and picks.
  `src/ui/play_diagram.gd` — the chalkboard drawing (cards and editor board).
- `src/game/play_call_menu.gd` — the in-match menu. `src/game/components/playbook_caller.gd` — picked playbooks in a
  match, the first-play call, receiving custom calls online. `src/game/components/route_art.gd` — pulls, pitch, spy art.
- Tests: `tests/test_playbook.gd` (validation, sim, AI, wire, storage), `tests/flow/segments/playbook_call.gd`
  (real keys: the first-play call, RUN tab, a card, Space, G pitches), `tests/visual/play_call_menu_test.gd`
  (`play-menu-*` captures), `tests/visual/playbook_editor_test.gd` (`playbook-editor-*`, `bots-playbook-pickers`).

## Open issues
- #10 C09 Offense depth: formations, audibles, hot routes, pre-snap motion
