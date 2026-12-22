# Quiet Hours

A third-person samurai sword-fighting game in Godot 4.5, being built up in stages. This
stage is the fighting only: a ronin on a bare lit baseplate, and every kind of enemy to spawn
and fight. No story yet.

The earlier modern stealth game (Pier 9, guns and fists) is at commit `4a09e75` on `main`
(tagged `modern-final`).

Play in the browser: https://claude.ai/artifact/DbGrnqQHToXki3MtFunZ1d

## Fighting
- Mostly automatic: you choose when and what kind of blow, the game picks the angle, the
  target (the one you push toward, or the one in front of the camera) and the step to reach it.
- Left click taps chain four light cuts (kesa, kiriage, shomen, tsuki). Hold it for a heavy cut.
  Mashing loses the rhythm: the chain fumbles and enemies parry more for a moment.
- Right click as a blow lands parries it and throws the attacker open. Held, it blocks at the
  height the blow comes in. Blocks cost guard; with no guard left you are broken for a moment.
  Space dodges.
- The white bolt over a head means a blow is coming. Two bolts: the samurai's crush, which
  breaks any block. Parry it or dodge it.
- A broken enemy can be finished: F.
- Q throws a knife (you carry five) at the enemy you face, or where the camera looks. Only a
  dodge avoids one, and it stops what the enemy was doing. Walk over a knife to pick it up.
- Now and then a blocked heavy cut locks the blades. Spam left click to push them over.
- A little blood on a clean cut, and it marks the ground.

## The enemies
- **Swordsman**: blocks, parries and dodges, and chains cuts.
- **Spearman**: keeps you at the end of his spear.
- **Samurai**: heavy armour soaks cuts and comes off in pieces; his crush can't be blocked.
- **Archer**: keeps his distance and shoots. Block, parry or dodge the arrows.

At most two cut at you at once; the rest circle and wait their turn.

## Controls
WASD move · Mouse look · Shift sprint · Alt walk · C crouch · Space dodge
Left click cut, hold for heavy · Right click parry, hold to block · Q knife · F finish · P pause
On the baseplate: 1 swordsman · 2 spearman · 3 samurai · 4 archer · 0 clear · R heal.
When you fall you get back up after two seconds.

On a phone (best held sideways): the left thumb moves (a stick appears where it lands; push
past the ring to sprint), a drag anywhere else looks around. Bottom right: Cut (tap, hold for
heavy), Block (tap to parry, hold to block), Dodge, Knife, Crouch, and Finish when someone can
be finished. Tap Cut fast in a blade lock. Top right: Spawn opens a row of enemies, Clear and
Heal; the bars pause.

## Run and test
- Open `project.godot` in Godot 4.5 (Compatibility renderer) and press Play.
- Sword fighting: `godot --headless --fixed-fps 60 -s tests/sword.gd`
- The moves and the rules of a duel: `godot --headless --fixed-fps 60 -s tests/moves_check.gd`
- The baseplate (spawning, clearing, falling, the HUD): `godot --headless --fixed-fps 60 -s tests/baseplate.gd`
- The phone controls: `godot --headless --fixed-fps 60 -s tests/touch.gd`
- The web build in a phone browser and on a computer (serve a build on port 8765 first):
  `node tests/web_phone.js [SHOT_DIR]`
- The phone controls on screen: `xvfb-run -a -s "-screen 0 2600x1300x24" godot --rendering-driver opengl3 --resolution 844x390 -s tools/render_touch.gd -- OUT_DIR`
- Each prints only problems and a one-line summary.
- The fighters: `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/render_fighters.gd -- OUT_DIR`
- Blood, sparks, the knife and the bow string up close: `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --fixed-fps 60 -s tools/render_fx.gd -- OUT_DIR`
- A move's contact sheet: `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/anim_sheet.gd -- OUT_DIR C_Kesa`
- The moves are keyframed poses in `scripts/moves.gd`, solved and baked by `scripts/pose_anim.gd`;
  the rules of a duel are in `scripts/duel.gd`.
- Web build for an artifact: `tools/pack_web.sh OUT_DIR` (needs the Web export templates).
- `tools/make_assets.py` makes the sound effects (nothing hums) and the generated textures;
  `tools/bake_outfits.py` paints the clothes onto the character textures.

## Credits
- Characters and animations: Quaternius, Universal Base Characters and Universal Animation Library (CC0, `assets/chars/LICENSE_CC0.txt`).
- Textures: Poly Haven (CC0).
- Font: Inter by The Inter Project Authors (SIL Open Font License 1.1, `assets/fonts/LICENSE_OFL.txt`).
- Sound effects and the generated textures are made by `tools/make_assets.py`.
