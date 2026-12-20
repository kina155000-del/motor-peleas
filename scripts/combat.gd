class_name Combat
extends RefCounted
## Reglas de combate puras (sin estado).
##
## Orden de resolución de un impacto (documentado en README):
## 1. invulnerabilidad -> 2. clasificar daño -> 3. bloqueo/parry ->
## 4. inmunidades -> 5. resistencias/vulnerabilidades -> 6. daño ->
## 7. empuje y estados.

const FAMILY := {
	"physical": "physical", "blunt": "physical", "slash": "physical", "pierce": "physical",
	"fire": "elemental", "water": "elemental", "ice": "elemental", "electric": "elemental", "wind": "elemental",
	"poison": "chemical", "acid": "chemical", "toxin": "chemical",
	"magic": "supernatural", "holy": "supernatural", "dark": "supernatural", "energy": "supernatural",
	"anti_magic": "special", "sonic": "special", "psychic": "special",
}


static func family_of(t: String) -> String:
	return FAMILY.get(t, "")


## Busca un valor por tipo exacto y, si no existe, por familia.
static func lookup(table: Dictionary, t: String, default_value: float) -> float:
	if table.has(t):
		return float(table[t])
	var fam := family_of(t)
	if fam != "" and table.has(fam):
		return float(table[fam])
	return default_value


static func compute_damage(dmg_list: Array, resist: Dictionary, immune: Array, guard: Dictionary, blocking: bool) -> float:
	var total := 0.0
	for e in dmg_list:
		var t: String = e["type"]
		var amt: float = e["amount"]
		if blocking:
			var m := lookup(guard.get("by", {}), t, float(guard.get("mitigation", 0.5)))
			amt *= (1.0 - clampf(m, 0.0, 1.0))
		if immune.has(t) or immune.has(family_of(t)):
			amt = 0.0
		var r := clampf(lookup(resist, t, 0.0), -1.0e9, 1.0)
		amt *= (1.0 - r)
		total += amt
	return total


## Convierte una hitbox local (mirando a la derecha) a coordenadas de mundo.
static func world_hitbox(pos: Vector2, facing: int, hb: Rect2) -> Rect2:
	var x := hb.position.x if facing > 0 else -(hb.position.x + hb.size.x)
	return Rect2(pos.x + x, pos.y + hb.position.y, hb.size.x, hb.size.y)
