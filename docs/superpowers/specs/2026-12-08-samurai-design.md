# Quiet Hours, samurai rework: design

Date: 2026-12-08. Status: approved. The owner answered the open questions and said to build
phase 1 ("first build the character models, fighting animation and fighting gameplay").

Where a line says **(my call)**, Claude filled it in and the owner hasn't agreed to it yet.
Everything else is the owner's own decision, from the chat and the game brain
(`games/quiet-hours.md` in rclogos44-svg/game-brain).

## 1. Intent

Quiet Hours becomes a samurai game, with good sword fighting at its heart and the skill tree kept.
It is a fighting game first. Stealth is good, but always optional. A good story comes later:
the mechanics come first, and the story is built once the game plays well.

The fights the owner likes are the cinematic blade play of the Star Wars film duels: lots of
blade on blade, not powers, and not much dodging. They want the fighting mostly automatic, but
against strong enemies who block, parry and dodge, some in heavy armour that takes more hits.
They want to parry and dodge too, and to have heavy attacks with skills for them on the tree.

**The idea that holds it together (my call):** exchanges are long because both sides defend, not
because cuts are weak. Blades meet again and again (blocks, parries, recoils, sparks), and a cut
that gets through is decisive. That gives the film's long clashing exchanges and keeps the swords
feeling real.

**What success looks like:**
- A fight against two or three strong swordsmen looks like a film duel: blades meet, both sides
  block and parry, a heavy cut or a parry breaks one of them open, a finishing cut ends it.
- You win by timing and reading the enemy, never by mashing.
- Sneaking past a camp or killing it quietly is a real, satisfying choice. Being seen starts a
  fight you can win.
- It runs smoothly in the browser.

## 2. Goals, non-goals, anti-goals

**Goals**
- Sword fighting that is mostly automatic, cinematic and easy to read.
- Strong enemies that block, parry, dodge and wear armour.
- Heavy attacks, with upgrades on the skill tree.
- Throwing knives as the ranged weapon.
- Optional stealth with the owner's hearing rules and a whistle.
- Simple jumping, vaulting and climbing.
- A small free-roam area. The story comes later.

**Non-goals for now**
- The story, characters, dialogue and missions. They get their own brainstorm once the
  mechanics play well.
- A big map, parkour, or anything focused on movement.
- Guns, bows and shuriken. The owner switched the ranged weapon to throwing knives.
- Powers or magic.
- Touch controls (later, if wanted). Multiplayer.

**Anti-goals (a failure even if it works)**
- Mashing wins an ordinary exchange. Blade locks are the one place where mashing is the point
  (owner).
- Fights that look weird: blades passing through bodies or through each other, swings at air,
  pops between moves. These are the owner's earlier complaints about the fist fights.
- Unfair fights: blows you couldn't see coming, or detection you couldn't read. Brain rule 6
  asks for room for error.
- Copying: no lightsaber glow, hum or Force, no names or signature systems, characters, levels or
  look from other games (Star Wars, Assassin's Creed, Ghost of Tsushima, Sekiro and so on).
  General genre ideas are fine, given their own look and names.
- A busy, colourful UI.
- Running badly in the browser.

## 3. Constraints

- Godot 4.5.1, Compatibility renderer, web export (no threads), published to the same artifact
  link. The modern version stays in git history (tagged), and the link shows the samurai game.
- All game code lives in the quiet-hours repo. The game-brain repo gets notes only.
- Keyboard and mouse.
- The brain's rules:
  - Research every new part first, with written sources and still pictures, and save a study
    note in the brain's `study/` folder.
  - Render your own work and critique it harshly.
  - Keep playtests saved as scripts; every bug gets a test. Short reports, few screenshots,
    fixes in batches.
  - Leave room for error.
- The brain's taste:
  - Simple UI with little colour.
  - A small world with a good story beats a huge map, and it must run smoothly.
  - Mechanics first.
- Copy no code, assets, names or levels from existing games.
- No free samurai characters exist (only paid or restricted models were found), so the clothes
  and armour are made for this game, on the existing Quaternius CC0 characters.

## 4. Approaches

1. **Rework Quiet Hours in place. (Picked by the owner.)** It keeps the same project and the same
   link, and reuses everything already built: the characters, the keyframed animation system, the
   animator layers, the fight system, guard AI and detection, the HUD, the skill tree, the saved
   tests and the web build. The guns, the docks and the modern clothes are replaced.
2. **A new, separate game that copies the good parts.** It keeps both games, but means two games
   to look after and a new link. Rejected for that.
3. **Ready-made samurai characters.** They would look better sooner, but there are no free ones,
   only paid or restricted models. Their skeletons may not fit the animation system, which risks
   redoing the fight animations. Rejected.

## 5. What exists today (what the rework builds on)

- `scripts/pose_anim.gd` and `scripts/moves.gd`: fight moves are keyframed poses (with IK, root
  motion and easing), baked into animations. Sword moves are authored the same way.
- `scripts/animator.gd`: the locomotion and fight-footwork blend, an upper-body layer, two
  cross-fading action slots and the down poses.
- `scripts/player.gd`: freeflow strikes that pick the enemy you push toward and lunge in, chain
  timing, anti-mash fumbles, a white counter bolt, block, dodge, context takedowns (paired and
  single), hit reactions with push-back, and a soft lock that squares the body up to the nearest
  enemy.
- `scripts/guard.gd`: patrol, suspicion, investigation, alert and search states; vision cones
  with a light meter; noise events; a table of attacks with tracking lunges; cover-up and
  riposte; attacker tokens (2 at once, 3 from wave 3); circling footwork.
- `scripts/game.gd`: the input map, perks (3 trees of 3) and the save, noise signals, slow motion
  and sounds.
- `scripts/level.gd`: the Pier 9 docks and the brawl baseplate.
- `tests/`: a job playtest (72 checks), a combat playtest (156 checks), render scripts and
  contact sheets.

## 6. The fighting

### Principle
Mostly automatic. The player decides *when* and *what kind*: a light cut, a heavy cut, a block or
parry, a dodge, a finisher, a knife. The game picks the actual cut, its angle and animation,
steps in to the right distance, and aims it at the enemy you push toward (or the one in front of
the camera), as the fists do now.

### Controls (my call, built on today's keys)
| Input | Action |
|---|---|
| Left click, tap | Light cut. Taps in rhythm chain into a combo of up to 4 or 5 cuts. |
| Left click, hold | Heavy cut. Slower; drains a blocking enemy's guard a lot; can be parried or dodged. |
| Right click, hold | Block, blade up. |
| Right click, tapped just before a blow lands | Parry. |
| Space, in a fight | Dodge: a short step, not a roll. |
| Space, out of a fight | Jump, vault or climb (section 9). |
| F | Finisher on a broken enemy; silent kill on an unaware one; takedown in context. |
| Q | Throw a knife. Tap throws at the target; hold to aim, release to throw. |
| G | Whistle. |
| Shift / C / Alt | Sprint / crouch / walk. E is use. |

### Your attacks
- **Light cuts** are quick, blockable and parryable. The game varies the angle (down, diagonal,
  across, rising, thrust) so a chain looks like real swordplay, not one swing repeated.
- **Heavy cuts** are slow, wind up visibly, and crush a block: a blocking enemy loses most of
  their guard, and armour comes off fast. The enemy can parry one if they read it, or step away.
- **Rhythm beats mashing.** Pressing in time with the cuts chains them. Mashing fumbles the chain,
  as the fists do now, and makes enemies more likely to parry you.
- **Draw cut (my call):** the sword is sheathed out of a fight. The first attack draws it with a
  fast cut, so starting a fight is cinematic too.

### Defending
- **Block** (hold): stops light cuts. Each blocked blow costs some of your guard.
- **Parry** (tap just before the blow lands): costs no guard. The attacker's arms are thrown wide,
  you get a short opening for a free cut, and their guard drops. The window is generous, about
  0.2 s (my call; brain rule 6). A white bolt over the attacker's head warns that a blow is
  coming, as now.
- **Dodge:** a short step with a brief moment where nothing hits you. It doesn't open the enemy
  up the way a parry does, so parrying stays the better answer (owner: not as much dodging). It
  is for heavy blows and crowds.
- **Unblockable blows (my call):** heavy armoured enemies have a blow that breaks any block. It
  must be parried or dodged. It has its own warning, readable but not borrowed from another
  game's symbol.

### Guard, health and armour
- **Guard (my call on the details):** everyone has one. Blocking drains it; being parried drains
  a lot; heavy cuts drain a lot. It refills when you stop taking blows. When it runs out, that
  fighter is **broken**: staggered and open. A broken enemy can be finished with F, using a
  cinematic paired finishing cut. A broken player can be cut freely for a moment.
- **Health (my call):** clean cuts are few and heavy. An unarmoured swordsman dies to about 2 or
  3 clean cuts, but blocks most cuts that come straight at him. The player survives about 5
  clean cuts. Health comes back slowly after a fight ends.
- **Armour:** armoured enemies take more hits. Cuts on armour do little to health and knock
  pieces off; heavy cuts strip it fast. Once the armour is gone, they take damage like anyone
  else.

### The enemies fight properly
- **They block:** blade meets blade, with sparks, a ring, and the attacker's sword recoiling.
- **They parry careless attacks:** mashing, attacking into a raised guard, or repeating the same
  rhythm. A parried player is thrown open for a moment.
- **They dodge:** stepping back or aside, mostly from heavy cuts.
- **They attack in turns:** at most 2 attack at once, 3 in harder waves (as now). The rest circle
  with footwork and threaten. Their blows track you until they commit, then they can't change
  direction, so a well-timed parry or dodge always works.
- **Types (my call):**
  - Swordsman: the core enemy.
  - Spearman: longer reach and thrusts. Keeps you at a distance; parry the thrust to get in.
  - Armoured samurai: heavy armour, heavy and unblockable blows. Comes in later waves.
  - Archer: keeps his distance and shoots. His draw is visible, and the arrow can be blocked
    (at a cost to guard) or dodged. Up close he backs away, and one clean cut kills him. He is
    on the baseplate from phase 1 (owner: all types), and later also at camps and on watch
    posts.

### Blades that really meet
This is the hardest part to get right, and the part the owner will notice. Because the game picks
the cut, it also knows the angle. Each cut is authored with a matching block (and parry) pose for
the defender, so the two blades cross at a known point. The attacker lunges to the distance where
they meet, the same way strikes land at contact distance now. Tests measure that the blades
actually meet, and that a blocked or parried blade never passes through a body.

### Finishers and kills
- Paired finishers on broken enemies: a few to start (a thrust, a diagonal cut, a turning cut),
  with more unlocked on the Sword branch.
- Silent kills on unaware enemies: from behind, from above (dropping off a roof) and from hiding.
  Silent kills use the short blade (my call).
- Kills are kills (my call): samurai fights end in death, not knockouts. The old notoriety system
  for killing goes.
- **Blood (owner: a little blood):** a short spray on clean cuts and dark marks on the ground.
  No limbs coming off.

### Blade locks (owner)
- **Rare.** Blade locks happen only now and then. A lock can start when two heavy cuts meet, or,
  seldom, when an enemy blocks your heavy cut. There is a long gap before the next one can happen
  (my call on the triggers).
- **Win it by spamming a key** (owner). The left click, the attack key, is the one to spam (my
  call). The enemy pushes back at a steady rate, so you must spam faster than they push.
- The camera moves in. Blades grind and the two faces are close.
- **Win:** the enemy is thrown off and broken, so you can finish them.
- **Lose:** you are shoved back and your guard breaks.

### Camera
- In a fight, the camera pulls back a little to keep you and the enemy you're fighting in frame.
- Finishers get a short slow motion and a closer angle (slow motion exists already).

## 7. Weapons

- **Katana**, the main weapon. The sword is made for this game: a curved blade, guard, wrapped
  grip and scabbard. It is held two-handed through IK. The player has no fists or guns any more.
- **Throwing knives:**
  - The player carries a handful, about 5 (my call).
  - Thrown knives can be picked up again.
  - A knife kills an unaware, unarmoured enemy silently.
  - On an enemy who is fighting, a knife interrupts their attack or opens them up. It doesn't
    kill outright.
  - A knife can break a lantern (section 8).
  - A knife that hits a wall or object is a loud noise (owner).
- **Enemy weapons:** katana for swordsmen, spear for spearmen, katana for armoured samurai, bow
  for archers.

## 8. Stealth and detection

Stealth stays optional everywhere. The existing system is kept: the vision cone, the meter, the
arcs at the screen edge, ? and ! over heads, and searching. These parts change:

- **Hearing (owner's rule):** guards facing away don't hear you, unless you sprint at them.
  Walking or crouching up behind a guard is silent, even right next to him.
- **Loud noises carry, and guards come to check them (owner):** a knife hitting something, sword
  clashes, a body falling, a lantern smashing.
- **Whistle (owner):** guards come to investigate where it came from. On top of that (my call):
  - Only the nearest guard in earshot comes.
  - A whistle has a short cooldown.
  - If you whistle again too soon, the guard comes wary, with his sword drawn.
- **Light:**
  - Lanterns and torches light the ground, and the light meter uses them, as it uses the lamps
    now.
  - A knife can break a lantern. That makes the spot darker, but it is a loud noise.
- **Hiding:** tall grass, the dark under porches and eaves, and rooftops (guards seldom look up).
- **The alarm (my call):**
  - A guard who sees you shouts, and nearby guards join in.
  - A camp has a bell or drum. A guard runs to it, and if he rings it, more come.
  - A knife can stop the runner.
- **Being seen always means a fight you can win:** the cap on attackers and on reinforcements
  holds.

## 9. Movement

Walk, run, sprint, crouch and sneak, as now (crouch stays quick). Movement is simple and the game
isn't about it (owner):
- jump across small gaps;
- vault low walls and fences;
- climb only at marked spots: ladders, stacked crates, eaves with a clear handhold.
- The marks are part of the world (worn wood, rope), not glowing UI (my call; taste: little
  colour).

## 10. The skill tree

The existing system stays: points, perks and the save. It gets three new branches with names and
contents by my call, about 5 skills each (the builder tunes the exact list):

- **Sword:** heavy attacks and their upgrades (a charged heavy cut, a running heavy), longer
  combos, a wider parry window, a free cut after a parry, more finishers.
- **Shadow:** quieter sprinting, faster silent kills, the kill from above, more knives, better
  distractions.
- **Body:** more health, light armour, a faster guard refill, faster recovery, and not being
  staggered by heavy blows.

Points come from arena waves now. Later they also come from clearing camps, finding hidden spots,
and story missions (my call).

## 11. The world (later phase)

- One small free-roam area that runs smoothly in the browser, with camps, patrols and hidden
  spots. Story missions come later, in the same area.
- **Setting (my call):**
  - A made-up province in feudal Japan, so the game doesn't get real history wrong or copy a
    real place.
  - At night, with moonlight, lanterns, fog and sometimes rain, which keeps the name Quiet
    Hours.
  - The name stays for now (my call).

## 12. Look

- Built on the existing characters:
  - Clothes are painted onto their textures (`tools/bake_outfits.py`).
  - Armour plates, hats and masks are extra meshes fixed to the bones.
  - The player is a plain ronin: dark kimono and hakama, with a straw hat in the world (my call).
  - The enemies are foot soldiers in light lacquered armour, and samurai in heavier armour.
- **Research first (brain rule 1):** sword technique (real stances, cuts, footwork, blocks);
  how film sword fights are choreographed to read on screen; samurai clothing and armour;
  feudal village and camp layouts. Use written sources and still pictures, saved as study notes
  in the brain.
- **Over the top but realistic,** as the brain's look notes say: real materials and weight, with
  bold, readable poses.
- **Phase 1 is on a baseplate (owner).** A small courtyard of packed earth at night, with
  wooden walls and lanterns, can come later (my call).

## 13. Build order (agreed)

1. **Character models, fight animations and fight gameplay, on a test baseplate (owner).**
   - The baseplate has every enemy type, and you spawn them yourself to test (owner): keys spawn
     a swordsman, a spearman, an armoured samurai or an archer, and one key clears them (my
     call).
   - It includes the katana and the other weapons, the new clothes and armour, the stance and
     footwork, cuts, blocks, parries, dodges, guard, armour, blade locks, finishers, knives in
     the fight, a little blood, sounds and the HUD.
   - No story yet (owner). The courtyard arena waits.
   - From this phase on, the title screen offers the samurai baseplate only. The docks job comes
     off the menu (it stays in git history), and its stealth systems are reused in phase 2 (my
     call).
2. **Stealth and the skill tree,** on a small samurai camp. This covers the hearing rules, the
   whistle, lanterns, hiding, silent kills, the alarm, the new tree and its skills,
   jumping, vaulting and climbing.
3. **The free-roam area.**
4. **The story and missions.** These get their own brainstorm first.

Each phase gets its own plan. The first plan covers phase 1 only.

## 14. How each phase is checked

These are the brain's rules, applied:
- Research and a study note before building.
- Saved headless tests that grow with every bug. For phase 1 they at least prove:
  - blades meet on blocks and parries, and never pass through a body;
  - mashing loses to rhythm;
  - parries open enemies;
  - guard break leads to a finisher;
  - armour takes more hits;
  - enemies block, parry and dodge;
  - no more than the allowed number attack at once;
  - nothing pops or slides between moves.
- Renders and contact sheets, critiqued harshly.
- A check in the browser before publishing.
- A short log line in the brain.

## 15. Left to the builder

- Every number: damage, guard costs, timing windows, speeds, ranges, knife count.
- Key poses and timing of every move, within the brain's research.
- Sound design (generated, or CC0 with credits).
- The exact skill list.
- The exact HUD shapes, within "simple, little colour". For example, a thin guard line over the
  enemy you're fighting, shown only once it has taken damage.
- The arena layout, and later the map layout.
- The code structure: what is rewritten and what is kept.
