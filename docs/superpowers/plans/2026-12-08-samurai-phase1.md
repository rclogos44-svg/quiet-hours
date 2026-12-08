# Samurai phase 1: fighters, sword animations and sword fighting on a test baseplate

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the modern fists-and-pistol game with samurai sword fighting. The fighters are a
ronin player and four enemy types: swordsman, spearman, armoured samurai and archer. They fight
on a baseplate where the owner spawns the enemies by key to test them.

**Architecture:**
- Sword moves are keyframed poses, the same way the fight moves are made now (`PoseAnim` +
  `Moves`). A new weapon-frame channel says where the weapon is; both hands follow it by IK, so
  every grip is exact and a cut and its block can be authored to cross at a known point.
- Fight rules live in one static class, `Duel`, as pure functions with unit tests.
- `Actor` gets the shared fighting core: actions with root motion, taking a cut, guard, armour,
  broken state and death. `Player` (input and camera) and `Guard` (enemy AI by type) build on
  that core.

**Tech Stack:** Godot 4.5.1 (GDScript, Compatibility renderer, web export without threads),
Python 3 with numpy, PIL and scipy for baking textures and sounds.

**Spec:** `docs/superpowers/specs/2026-12-08-samurai-design.md` (phase 1 in section 13).

## Global Constraints

**Engine and project**
- Godot 4.5.1, `gl_compatibility` renderer, web export "Web" without threads.
- `tools/pack_web.sh OUT` builds the web version. It is published to the same artifact,
  slug `65f6b9a7-ebb6-4df2-85af-fc4afa314c6c`.
- Character space: the body faces +Z, +X is the body's left, +Y is up, in metres.
  Rotations are Euler YXZ in degrees.

**Owner rules**
- A little blood: a short spray and dark marks on the ground. No limbs come off.
- Blade locks are rare and won by spamming a key: the left mouse button.
- Phase 1 is fighters, fight animations and fight gameplay only. No story.
- A baseplate where every enemy type can be spawned by key.
- No guns and no fists. The ranged weapon is throwing knives.

**Copying**
- No code, assets, names, characters, levels or signature look from other games or films.
- No lightsaber glow or hum.
- CC0 or self-made assets only, with credits in the README.

**Interface and tests**
- The UI is simple, with little colour: white text in the Inter font and thin lines.
- Each test prints only its problems and a one-line summary. Run them with:
  - `godot --headless --fixed-fps 60 -s tests/moves_check.gd` for the poses;
  - `godot --headless --fixed-fps 60 -s tests/sword.gd` for the gameplay.
- Every bug found gets a check in one of them.

**Process**
- The brain's rules: research with pictures and write a study note first; render your own work
  and critique it harshly; check in the browser before publishing; log a short line in the brain.
- Commits end with the session's attribution lines.

**Numbers fixed by the spec (my calls, recorded there)**
- Parry window: 0.2 s before a blow lands.
- Damage and armour:
  - An unarmoured swordsman dies to 2 or 3 clean cuts.
  - The player survives about 5 clean enemy cuts.
  - Armoured samurai lose armour before health.
- Two attackers at once. The archer dies to one clean cut.
- About 5 knives. A knife interrupts a fighting enemy and kills an archer.

## Review Focus

1. **Spawning many enemies at once** (holding a spawn key). Expect at most 2 to attack at a
   time, nobody spawning inside the player or each other, and the frame rate holding.
   Pinned in Task 9: `spawn_twelve_still_two_attackers`.
2. **The player dies or the target dies mid-move** (during a lunge, a blade lock or a
   finisher). Expect nothing frozen, no errors, and moves on a freed enemy to end cleanly.
   Pinned in Task 7: `target_freed_mid_cut` and `death_during_lock`.
3. **Blocking or parrying with nothing coming, or from behind.** Expect a block from behind to
   fail, and a mistimed parry to just be a block. Pinned in Task 4: `outcome_from_behind`.
4. **Clearing (0) during a fight** (a lock, a finisher, knives in flight). Expect everything to
   reset, with no dangling camera or locked input. Pinned in Task 9: `clear_mid_lock`.
5. **Knives:** throwing with none left, picking them up off a cleared plate, and a knife hitting
   an archer's arrow. Expect no knife count below 0, pickup to always work, and projectiles to
   ignore each other. Pinned in Task 8: `knife_count_floor` and `pickup_after_clear`.

---

### Task 0: Research and study notes (brain rule 1)

**Files:**
- Create: `../rclogos44-svg/game-brain/study/sword-fighting.md`
- Create: `../rclogos44-svg/game-brain/study/samurai-dress-armour.md`

Both follow `study/TEMPLATE.md`.

- [ ] Read written sources and look at still pictures on:
  - kenjutsu and kendo stances (chudan, jodan, hasso, waki), the basic cuts (kesa, kiri-age,
    shomen, tsuki) and footwork (okuri-ashi);
  - how film and stage fights are choreographed to read on camera: aim at the blade not the
    body, clear tells, rhythm;
  - ashigaru and samurai dress and armour: jingasa, do, kusazuri, sode, kabuto, menpo,
    suneate, hakama;
  - yari and yumi handling.
- [ ] Write both notes, and say in each which pictures were actually looked at.
- [ ] Commit them in the brain repo. Its push is blocked; say so in the report.

### Task 1: Weapon grips and weapon meshes

**Files:**
- Modify: `scripts/pose_anim.gd`
- Create: `scripts/weapons.gd`
- Create: `tests/moves_check.gd`

**Interfaces:**
- Produces, in `PoseAnim`:
  - Pose channels:
    - `"w"`: Vector3, the weapon grip point in character space.
    - `"wd"`: Vector3, the blade direction from the grip to the tip.
    - `"we"`: Vector3, the edge direction.
    - `"two"`: float, where the second hand holds on, along `wd`. 0 means one-handed.
  - These channels hold their neighbour's value when a key leaves them out, like `ik`.
  - A move-level key `"main": "r" | "l"` names the hand that holds the weapon (default `"r"`).
  - `static func grip_xform(side: String) -> Transform3D` gives the weapon frame in the hand
    bone's local space: +Y is the blade, +Z is the edge, and the origin is the centre of the
    closed fist.
  - `static func weapon_frame(pose: Dictionary, side := "r") -> Transform3D` gives the actual
    weapon frame in character space after solving. It is used by the tests and by contact
    checks.
- Produces, in `Weapons`. Each mesh's origin is the main grip, +Y is the blade and +Z the edge:
  - `static func katana() -> Node3D`: blade from y 0.06 to 0.76, curved 1.8 cm, tsuba at
    y 0.055, handle down to y -0.21.
  - `static func saya() -> Node3D`
  - `static func yari() -> Node3D`: butt at -0.45, head from 1.55 to 1.85.
  - `static func yumi() -> Node3D`: tips at +1.3 and -0.7.
  - `static func arrow() -> Node3D`
  - `static func knife() -> Node3D`: 0.2 m long.
  - Constants: `KATANA_EDGE := Vector2(0.06, 0.76)`, `YARI_HEAD := Vector2(1.55, 1.85)`,
    `TWO_KATANA := -0.155`, `TWO_YARI := 0.6`.

- [ ] Write `tests/moves_check.gd` with the check `grip_follows_weapon_frame`. For three test
  poses with `w`/`wd`/`we` set and `two = TWO_KATANA`, the solved `weapon_frame` must be within
  0.015 m and 4° of the request. The left wrist must be within 0.03 m of the point that
  `grip_xform("l")` would put on the handle.
- [ ] Run it and see it fail, because the channels don't exist yet.
- [ ] Implement the channels. In `solve()`, before IK, turn the weapon frame into `ik.hand_r` /
  `ik.hand_l` targets and absolute hand rotations, using `H = S * grip_xform(side).inverse()`.
  `grip_xform` is derived from the rest bones:
  - the blade runs from the pinky knuckle toward the index knuckle;
  - the edge points along the fingers;
  - the origin is the fist centre.
- [ ] Run it and see it pass. Then render the katana, yari, yumi and knife in hand with
  `tools/render_char.gd` and critique them.
- [ ] Commit.

### Task 2: Samurai fighters (models)

**Files:**
- Modify: `tools/bake_outfits.py`
- Modify: `scripts/char_builder.gd`
- Modify: `scripts/actor.gd` (remove the pistol and holster)

**Interfaces:**
- Produces `CharBuilder.build_fighter(kind: String) -> Node3D` for kinds `"ronin"` (the
  player), `"swordsman"`, `"spearman"`, `"archer"` and `"samurai"`. It returns a dressed model
  with its armour, an `Anim` player, and metadata `"armour_parts": Array[Node3D]` in the order
  they break off.
- Produces `Actor.setup_fighter(kind: String) -> void`, which replaces `setup_body`. It attaches
  the right weapon at `grip_xform`, the saya on the left hip for katana users, and a quiver for
  the archer.

- [ ] Paint the outfits onto the textures (`kimono`, `hakama`, `obi`, `tabi`/`waraji` regions)
  for five outfits:
  - ronin: indigo and charcoal;
  - ashigaru swordsman: brown with a dark red accent;
  - ashigaru spearman: brown with an ochre accent;
  - archer: grey-green;
  - samurai: black and dark red.
- [ ] Build the armour and dress meshes on bone attachments:
  - jingasa, a lacquered do and kusazuri for the ashigaru;
  - kabuto, menpo, do, sode, kusazuri and suneate for the samurai;
  - a hachimaki and quiver for the archer;
  - flared hakama legs (thigh and shin cones) for everyone.
- [ ] Lacing and plate rows come from one shared lamellar `ShaderMaterial`.
- [ ] Render all five standing, side by side, with `tools/render_char.gd`. Critique them
  harshly: the silhouette must read as samurai and not as a modern soldier. Fix, re-render.
- [ ] Commit.

### Task 3: Sword moves

**Files:**
- Rewrite: `scripts/moves.gd` (class `Moves`; the boxing moves go, and `with()` and `_shuffle()`
  stay)
- Modify: `scripts/animator.gd`
- Modify: `tests/moves_check.gd`

**Interfaces:**
- Produces `Moves.all() -> Dictionary` with these names:
  - Footwork. `<P>` is `""` for the katana, `"Sp"` for the spear and `"Bow"` for the bow:
    - `<P>Fight_Idle`, `<P>Fight_Fwd`, `<P>Fight_Back`, `<P>Fight_Left`, `<P>Fight_Right`.
  - Cuts. Each is in `Duel.CUTS` with its zone:
    - `C_Kesa` (L), `C_Kiriage` (R), `C_Shomen` (H), `C_Tsuki` (M);
    - `C_Heavy` (H), `C_Draw` (R);
    - `Sp_Thrust` (M), `Sp_Sweep` (L);
    - `H_Crush` (H, unblockable).
  - Generated from each cut's hit pose: `<cut>_Bounce` and `<cut>_Parried`.
  - Blocks: `Blk_L`, `Blk_R`, `Blk_H` and `Blk_M` (upper-body loops), plus `SpBlk_M`.
  - Parries: `Par_L`, `Par_R`, `Par_H` and `Par_M` (0.4 s).
  - Reactions: `R_Cut_L`, `R_Cut_R`, `R_Cut_M` and `Broken` (1.0 s).
  - Deaths (down poses): `Die_Back` and `Die_Fwd`.
  - Finishers: `Fin_Thrust` with `V_Fin_Thrust`, and `Fin_Kesa` with `V_Fin_Kesa`.
  - Dodges: `Dodge_B`, `Dodge_L` and `Dodge_R` (0.45 s, 1.2 m).
  - `Throw_Knife` (upper body), `Bow_Draw` and `Bow_Loose`.
  - Blade lock: `Lock_Hold` (loop), `Lock_Shove` and `Lock_Thrown`.
- Produces `Moves.CONTACT := {"sword": 1.5, "spear": 2.3}`, the root-to-root distance at a cut's
  hit.
- Produces `Moves.ZONE_PT`, the contact point in the defender's space:
  - `L`: (0.32, 1.45, 0.42)
  - `R`: (-0.32, 1.40, 0.42)
  - `H`: (0.0, 1.85, 0.35)
  - `M`: (-0.05, 1.2, 0.55)
- Produces `Animator.create(char_root, style := "")`, where style is the footwork prefix. The
  block loops join `UPPER`, and the deaths and finisher victims join `DOWN`.
- Each cut's hit key is computed so that its blade passes through the zone point mapped into
  the attacker's space, `(-x, y, CONTACT - z)`, at 0.55 to 0.7 m along the blade.

- [ ] Add these checks to `tests/moves_check.gd`:
  - `blades_meet_<cut>`: at the hit time, with the defender at `CONTACT`, the segment distance
    between the cut's edge and the matching block's edge is under 0.06 m. The contact is
    between 35% and 95% along the attacker's edge, and between 15% and 80% along the
    defender's.
  - `tip_clear_<cut>`: at the hit time, the attacker's tip is more than 0.25 m from the
    defender's spine line.
  - `starts_ends_in_stance_<move>`: every action that isn't a down pose starts and ends within
    0.03 m of its style's stance, at the hands and feet.
  - `footwork_no_slide_<loop>`: a planted foot moves less than 0.03 m.
  - `two_hands_<move>`: for two-handed moves, the left wrist stays within 0.04 m of the handle
    on every baked frame.
- [ ] Run them and see them fail, then author the moves until they pass.
- [ ] Look at contact sheets (`tools/anim_sheet.gd`) of every cut and its block, at the hit
  time, side on. Critique them and fix.
- [ ] Commit.

### Task 4: Fight rules (`Duel`)

**Files:**
- Create: `scripts/duel.gd`
- Modify: `tests/moves_check.gd`

**Interfaces:**
- `const CUTS` maps a name to `{anim, zone, hit, len, next, dmg, guard, heavy, unblockable, reach,
  style}`. Player light cuts do 26 damage and 20 guard; the heavy cut does 45 damage and 55
  guard. Enemy cuts do 20 damage and 18 guard (`H_Crush` 34). Spear cuts have reach 2.3.
- Constants:
  - `PARRY_WINDOW := 0.2`
  - `GUARD_REGEN := 20.0` (per second, after 1.2 s without a blow)
  - `BROKEN_SECS := {"player": 1.0, "enemy": 1.6}`
  - `PARRIED_GUARD := 40.0`
  - `LOCK_PRESS := 0.08`
  - `LOCK_PUSH := 0.4` (samurai 0.48)
  - `LOCK_GAP := 25.0`
  - `LOCK_MAX := 4.0`
- `static func outcome(cut: Dictionary, d: Dictionary) -> String`. `d` holds `blocking: bool`,
  `parry_age: float` (-1 if no parry press), `dodging: bool`, `guard: float` and
  `facing: float` (the dot of the defender's forward with the direction to the attacker). It
  returns `"dodged"`, `"parried"`, `"blocked"`, `"guard_break"` or `"clean"`:
  - A parry needs `0 <= parry_age <= PARRY_WINDOW` and `facing > 0.3`. It works on unblockable
    blows.
  - A block needs `facing > 0.3` and a blow that isn't unblockable. If guard minus the cut's
    guard cost is 0 or less, it is `"guard_break"`.
- `static func damage(cut: Dictionary, armour: float) -> Vector2`, returning x = health damage
  and y = armour damage:
  - With armour above 0, health takes 15% and armour takes the cut's damage, or double for a
    heavy cut.
  - Without armour, health takes all of it.
- `static func lock_chance(cut: Dictionary, defender_kind: String, since_last: float) -> float`:
  - 0 if `since_last < LOCK_GAP` or the cut isn't heavy;
  - otherwise 0.2 for a swordsman, 0.3 for a samurai, 0 for others.
- `static func lock_step(meter: float, presses: int, push: float, dt: float) -> float`, clamped
  to 0..1.

- [ ] Write the checks `outcome_parry_window`, `outcome_block_costs_guard`,
  `outcome_unblockable`, `outcome_from_behind` (facing -1: a block or parry press gives
  `"clean"`), `damage_armour_first`, `lock_rare` (chance 0 within 25 s), and
  `lock_needs_spam` (5 presses a second against push 0.4 doesn't win in 4 s; 9 a second does).
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Commit.

### Task 5: The shared fighting core (`Actor`)

**Files:**
- Modify: `scripts/actor.gd`
- Create: `tests/sword.gd` (the harness, copied in shape from `tests/combat.gd`)

**Interfaces:**
- State on `Actor`:
  - `var guard := 100.0`, `var max_guard := 100.0`, `var armour := 0.0`,
    `var broken_t := 0.0`
  - `var act := {}`
  - `var kind := ""`: "ronin", "swordsman", "spearman", "archer" or "samurai"
  - `var blocking := false`, `var parry_at := -9.0`, `var invuln := 0.0`
- Functions:
  - `func play_act(name: String, act_kind: String, target: Actor = null, opts := {}) -> void`.
    Root motion comes from the move's `move` channel, plus a lunge that puts the target at
    `opts.contact` when the hit lands. A target closer than the contact distance is not lunged
    into.
  - `func act_step(delta: float) -> void`, called by the subclasses.
  - `func defend_state(attacker: Actor) -> Dictionary`, the input to `Duel.outcome`.
  - `func take_cut(cut: Dictionary, from: Actor) -> String`. It resolves the cut with `Duel`,
    applies damage, armour (breaking parts off at 66% and 33%) and guard, plays the reaction,
    bounce or parried move, sparks and blood, and returns the outcome.
  - `func on_cut_result(outcome: String, cut: Dictionary, target: Actor) -> void`, which the
    attacker gets: on a block it plays `<cut>_Bounce`, on a parry `<cut>_Parried` and is open
    for 0.8 s.
  - `func die(from: Actor, fall: String) -> void`.
  - `func break_guard() -> void`.
  - `signal fell`.

- [ ] Write these checks in `tests/sword.gd`, with two scripted actors (a player and a
  swordsman, both with AI off):
  - `cut_lunges_to_contact` (within 0.12 m of `CONTACT` at the hit);
  - `blocked_cut_bounces` (the attacker plays `_Bounce`, and the defender's guard drops by the
    cut's guard cost);
  - `clean_cut_reacts_and_pushes` (a push of 0.1 to 0.6 m, and no jump over 0.1 m in one
    frame);
  - `parried_attacker_open` (open for at least 0.7 s);
  - `guard_break_then_broken` (`broken_t` > 0);
  - `armour_absorbs` (a samurai's health falls at most 15% of the damage while armour lasts);
  - `armour_parts_fall` (at 33% armour, two parts have come off);
  - `death_falls_once`.
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Commit.

### Task 6: Player sword controls

**Files:**
- Rewrite the combat half of `scripts/player.gd`. The pistol, fists, takedowns, ledger and
  stealth visibility go.
- Modify: `scripts/game.gd` (inputs: `fire` LMB, `aim` RMB, `jump` Space, `knife` Q, `finish` F,
  and `spawn1`..`spawn4`, `spawn0`)

**Interfaces:**
- Consumes the Actor core (Task 5), `Duel` (Task 4) and `Moves` (Task 3).
- Controls:
  - **LMB tap:** a light cut. The chain is `C_Kesa`, `C_Kiriage`, `C_Shomen`, `C_Tsuki`, and
    the next cut can start at the cut's `next` time.
  - **LMB held 0.3 s:** `C_Heavy`.
  - **Mashing** (5 presses in 0.7 s) fumbles the chain, as now, and raises enemy parry odds
    for 1.5 s (`player.mashing_t`).
  - **RMB held:** block. The block loop matches the zone of the nearest incoming cut, and is
    `Blk_M` otherwise.
  - **RMB press:** sets `parry_at`.
  - **Space:** dodge in the input direction (back if none), with 0.3 s of invulnerability and a
    0.5 s cooldown.
  - **F on a broken enemy within 2.5 m:** a paired finisher (Task 7).
  - **Q:** a knife (Task 8).
- The sword is sheathed after 6 s with no live enemy within 15 m. The first cut while sheathed
  is `C_Draw`.
- The soft lock and footwork are kept as now (`LOCK_RANGE` 6, `FIGHT_MOVE` 1.8).
- Camera: while fighting, the arm pulls back to 3.6 m and frames you and the enemy you're
  fighting. Finishers get `Game.slowmo(0.35, 0.4)` and the arm closes to 2.2 m.

- [ ] Write these checks:
  - `tap_chain_order`;
  - `hold_makes_heavy`;
  - `mash_fumbles_and_raises_parry`;
  - `block_zone_follows_incoming`;
  - `parry_press_in_window_parries`;
  - `late_parry_is_block`;
  - `dodge_avoids_and_cools_down`;
  - `draw_cut_when_sheathed`;
  - `body_faces_target_when_cutting` (a dot above 0.9 at the hit).
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Commit.

### Task 7: Enemy AI by type, blade locks and finishers

**Files:**
- Rewrite: `scripts/guard.gd` (class `Guard`, group `"guards"`). The stealth perception goes
  (kept in the git tag `modern-final` for phase 2).

**Interfaces:**
- `func setup_enemy(lvl: Level, p: Player, kind: String) -> void`. Health by kind:
  - swordsman: 60;
  - spearman: 55;
  - samurai: 70, with armour 80;
  - archer: 25.
- Attacker tokens: `static var max_attackers := 2`, with at least 0.25 s between attack
  starts. Others circle at a ring of 2.7 to 3.6 m with footwork (as now). Spearmen ring at
  3.2 to 4.0 m, and archers keep 9 to 14 m.
- Defence, decided when the player's cut starts. The block or parry is timed to be set by the
  hit:
  - block chance: swordsman 0.6, samurai 0.7, spearman 0.45;
  - parry chance: 0.15, or 0.45 while `player.mashing_t > 0`;
  - dodge chance on a heavy cut: 0.3;
  - a broken or staggered enemy doesn't defend.
- Attacks:
  - swordsman: light cuts, sometimes a chain of 2;
  - spearman: `Sp_Thrust` and `Sp_Sweep`;
  - samurai: cuts and `H_Crush`, which has its own warning, a double bolt;
  - archer: `Bow_Draw`, a 0.8 s visible draw, then `Bow_Loose` with an arrow at 30 m/s.
    Arrows can be blocked (guard 15) and dodged.
- Blade lock:
  - `func start_lock(p: Player) -> void` and `func end_lock(won_by_player: bool) -> void`.
  - It triggers from `Duel.lock_chance` when the player's heavy cut is blocked.
  - Both stand 0.9 m apart and play `Lock_Hold`, while the camera closes in.
  - The meter starts at 0.5. LMB presses push it up (`Duel.lock_step`). At 1 the player wins
    (`Lock_Shove`, and the enemy is thrown and broken); at 0 the player loses (thrown, guard
    broken). After 4 s, whoever is ahead wins.
- Finisher: `func finished_by(p: Player, fin: String) -> void`. It is a paired move: the
  victim plays `V_<fin>` and dies on its last frame.

- [ ] Write these checks:
  - `two_attackers_max`;
  - `enemies_block_parry_dodge` (over 40 scripted cuts each happens at least once, with rates
    within ±0.15 of the table);
  - `spear_keeps_reach`;
  - `crush_breaks_block`;
  - `crush_parryable`;
  - `archer_keeps_distance_and_shoots`;
  - `arrow_blockable`;
  - `lock_rare_and_spammable` (forced: 9 presses a second wins, none loses);
  - `finisher_kills_broken`;
  - `target_freed_mid_cut`;
  - `death_during_lock`.
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Commit.

### Task 8: Knives, blood, sparks and sounds

**Files:**
- Create: `scripts/projectile.gd` (class `Projectile`: a knife or an arrow)
- Modify: `scripts/fx.gd`
- Modify: `tools/make_assets.py`
- Modify: `scripts/game.gd` (the sound list)

**Interfaces:**
- `Projectile.throw(parent: Node, kind: String, from: Vector3, dir: Vector3, owner: Actor) ->
  Projectile`. A knife flies at 24 m/s and falls with gravity × 0.5. On an enemy it does 35
  damage and interrupts their attack. On the ground or a wall it sticks, makes a loud noise
  (`Game.make_noise` 12 m, kind `"knife"`), and can be picked up within 1.2 m. Projectiles
  ignore each other.
- The player starts with `knives := 5`. Q throws one at the locked or picked target, or along
  the camera.
- `Fx.sparks(parent, at: Vector3, dir: Vector3, big: bool)`
- `Fx.blood(parent, at: Vector3, dir: Vector3)`: a short spray of about 20 particles, plus up to
  2 ground marks. There are at most 40 marks on the plate; the oldest fade out.
- Sounds made by `make_assets.py`:
  - `clash`, `parry`, `cut`, `draw`, `sheathe`, `knife_throw`, `knife_thud`, `bow`, `arrow`,
    `grind`, `armour`;
  - `body` is kept.

- [ ] Write these checks:
  - `knife_hits_and_interrupts`;
  - `knife_kills_archer`;
  - `knife_count_floor`;
  - `knife_pickup`;
  - `pickup_after_clear`;
  - `blood_marks_capped`.
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Commit.

### Task 9: The test baseplate, HUD, and retiring the modern game

**Files:**
- Modify: `scripts/main.gd`. The title has one button, "Baseplate". The job mode, prep, result
  and Pier 9 flows go.
- Modify: `scripts/level.gd`. Keep the helpers and `_arena()`; remove the docks.
- Modify: `scripts/hud.gd`
- Modify: `README.md`
- Remove: `tests/playtest.gd`, `tests/combat.gd`, `tests/shots.gd`, `tests/brawl_shots.gd`
- First: `git tag modern-final` on the current main, and push the tag.

**Interfaces:**
- `main.spawn(kind: String, at := Vector3.INF) -> Guard`. By default the enemy spawns 9 to 12 m
  from the player, inside the plate, and at least 1.5 m from anyone.
- Keys:
  - 1 swordsman, 2 spearman, 3 samurai, 4 archer;
  - 0 clears every enemy, projectile and blood mark, and ends any lock;
  - R heals the player.
- When the player dies: "You fell". After 2 s they get back up at full health, and enemies stay.
- The HUD:
  - bottom left: thin health and guard lines and the knife count;
  - over the enemy you're fighting: a thin guard line, shown once it has taken damage;
  - the white bolt (a double bolt for `H_Crush`);
  - during a lock: a centred meter with "Spam left click";
  - bottom right: a dim one-line spawn help.

- [ ] Write these checks:
  - `spawn_each_kind`;
  - `spawn_twelve_still_two_attackers`;
  - `clear_mid_lock`;
  - `death_and_back_up`;
  - `hud_lock_meter_shows`;
  - `no_mouse_jump_after_capture` (carried over from the old playtest).
- [ ] Run them and see them fail. Implement. Run them and see them pass.
- [ ] Update the README: fighting, controls, run and test, and credits.
- [ ] Commit, and push with the tag.

### Task 10: Render, critique, browser check, publish, log

**Files:**
- Create: `tests/sword_shots.gd`. It renders the five fighters; the stance; each cut at
  contact against its block; a parry; a guard break; a blade lock; a finisher; blood; the HUD;
  and a crowd of every type.

- [ ] Render. Critique harshly against the spec's anti-goals: blades through bodies, pops, a
  modern look, a busy UI. Fix in one batch, re-render, and add a check for every bug.
- [ ] Measure the time to bake the moves at startup. If it is over 3 s in the browser,
  pre-bake the moves to `.res` in the repo with a tool and load them.
- [ ] Build the web version with `tools/pack_web.sh` to a new folder. Check it in headless
  Chromium: it loads, the baseplate starts, every spawn key works, there are no console errors.
- [ ] Publish with `publish_files` (patch; `list_files` first).
- [ ] Write a playtest log line in the brain. Commit and push the game repo.
