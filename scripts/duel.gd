class_name Duel
## The fight rules, as pure functions: what a cut does to a defender, how much it hurts,
## and the rare blade lock. No nodes here, so everything is checked in tests/moves_check.gd.

## A parry press counts if it came this many seconds before the blow lands, or less.
const PARRY_WINDOW := 0.2
## Guard refills this much a second, once GUARD_WAIT seconds pass without a blow.
const GUARD_REGEN := 20.0
const GUARD_WAIT := 1.2
## How long a fighter whose guard ran out stays broken (staggered and open).
const BROKEN_SECS := {"player": 1.0, "enemy": 1.6}
## Guard lost by an attacker whose cut was parried.
const PARRIED_GUARD := 40.0
## Blade lock: each attack press moves the meter this much toward a win; the enemy pushes it
## back this much a second; locks can't start again for LOCK_GAP seconds; LOCK_MAX ends one.
const LOCK_PRESS := 0.08
const LOCK_PUSH := 0.4
const LOCK_PUSH_SAMURAI := 0.48
const LOCK_GAP := 25.0
const LOCK_MAX := 4.0
## A defender only blocks or parries what comes from in front (dot of forward and the
## direction to the attacker).
const FRONT := 0.3
## On armour, health takes this share of a cut; the armour takes the rest.
const ARMOUR_LEAK := 0.15

## Damage and guard cost by who cuts. The player's cuts are the stronger ones.
const PLAYER_CUT := {"dmg": 26.0, "guard": 20.0}
const PLAYER_HEAVY := {"dmg": 45.0, "guard": 55.0}
const ENEMY_CUT := {"dmg": 20.0, "guard": 18.0}
const ENEMY_CRUSH := {"dmg": 34.0, "guard": 40.0}
## Cuts only enemies make, with their values; every other cut is the player's.
const ENEMY_ONLY := {"Sp_Thrust": ENEMY_CUT, "Sp_Sweep": ENEMY_CUT, "H_Crush": ENEMY_CRUSH}
const HEAVY := ["C_Heavy", "H_Crush"]
const UNBLOCKABLE := ["H_Crush"]
const LOCK_CHANCE := {"swordsman": 0.2, "samurai": 0.3}

## name -> {anim, zone, hit, len, next, dmg, guard, heavy, unblockable, reach, style}.
## Zone and reach come from Moves.CUTS; hit, len and next (when the next cut of a chain may
## start: the end of the follow-through) from the move itself, so nothing is copied.
static var CUTS: Dictionary = _build()


static func _build() -> Dictionary:
	var out := {}
	var M := Moves.all()
	for n: String in Moves.CUTS:
		var m: Dictionary = M[n]
		var hit: float = m["hit"]
		var next: float = m["len"]
		for k: Array in m["keys"]:
			if k[0] > hit + 0.001:
				next = k[0]
				break
		var style: String = Moves.CUTS[n]["reach"]
		var vals: Dictionary = ENEMY_ONLY.get(n, PLAYER_HEAVY if n in HEAVY else PLAYER_CUT)
		out[n] = {
			"anim": n, "zone": Moves.CUTS[n]["zone"], "hit": hit, "len": m["len"], "next": next,
			"dmg": vals["dmg"], "guard": vals["guard"], "heavy": n in HEAVY,
			"unblockable": n in UNBLOCKABLE, "reach": Moves.CONTACT[style], "style": style,
		}
	return out


## A cut as made by the player or by an enemy (enemies hit softer with the shared cuts).
static func cut(name: String, by_player: bool) -> Dictionary:
	var c: Dictionary = CUTS[name]
	if by_player or ENEMY_ONLY.has(name):
		return c
	return Moves.with(c, ENEMY_CUT)


## What a cut does. d: blocking, parry_age (-1 if no press), dodging, guard, facing.
## Returns "dodged", "parried", "blocked", "guard_break" or "clean".
static func outcome(c: Dictionary, d: Dictionary) -> String:
	if d.get("dodging", false):
		return "dodged"
	# a thrown knife is too quick and small to block or parry: only a dodge avoids it
	if c.get("sure", false):
		return "clean"
	var front: bool = d.get("facing", 1.0) > FRONT
	var age: float = d.get("parry_age", -1.0)
	if front and age >= 0.0 and age <= PARRY_WINDOW:
		return "parried"
	if front and d.get("blocking", false):
		# An unblockable blow breaks any block.
		if c.get("unblockable", false) or d.get("guard", 0.0) - c["guard"] <= 0.0:
			return "guard_break"
		return "blocked"
	return "clean"


## x: health damage, y: armour damage. Armour soaks most of a cut; heavy cuts strip it fast.
static func damage(c: Dictionary, armour: float) -> Vector2:
	var dmg: float = c["dmg"]
	if armour > 0.0:
		return Vector2(dmg * ARMOUR_LEAK, dmg * (2.0 if c.get("heavy", false) else 1.0))
	return Vector2(dmg, 0.0)


## The chance that a blocked heavy cut turns into a blade lock. Rare by design.
static func lock_chance(c: Dictionary, defender_kind: String, since_last: float) -> float:
	if since_last < LOCK_GAP or not c.get("heavy", false):
		return 0.0
	return LOCK_CHANCE.get(defender_kind, 0.0)


## One frame of a blade lock: presses push the meter up, the enemy pushes it down.
static func lock_step(meter: float, presses: int, push: float, dt: float) -> float:
	return clampf(meter + presses * LOCK_PRESS - push * dt, 0.0, 1.0)
