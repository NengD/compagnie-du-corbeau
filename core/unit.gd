class_name Unit
extends Resource
## Un combattant : attributs, équipement, état de combat. Sérialisable en dictionnaire.

static var next_id: int = 1

@export var id: int = 0
@export var unit_name: String = ""
@export var background: String = ""  ## nom affiché de l'origine / du type d'ennemi
@export var side: String = "p"  ## "p" joueur, "e" ennemi
@export var faction: String = "p"  ## "p", "b" brigands, "g" goules
@export var leader: bool = false
@export var sprite: String = ""  ## figurine d'une créature (calque unique, ex. "wolf", "ogre") ; vide = figurine humaine en calques
@export var xp_value: int = 0  ## XP donnée à celui qui le tue
@export var foe_key: String = ""  ## clé de Data.FOE d'où vient l'ennemi (vide pour les hommes de la compagnie)
@export var immobile: bool = false  ## ne joue jamais (chariot de convoi)

@export var hp_max: int = 50
@export var fat_max: int = 100
@export var resolve: int = 40
@export var initiative: int = 100
@export var melee_skill: int = 50
@export var ranged_skill: int = 30
@export var melee_def: int = 0
@export var ranged_def: int = 0

@export var weapon: String = "gourdin"
@export var shield: bool = false
@export var shield_kind: String = "rondache"  ## type du bouclier porté (voir core/shields.gd) ; défaut = bouclier rond
@export var head: String = "none"
@export var body: String = "tunique"
@export var arm_h: int = 0
@export var arm_b: int = 0
var arms: String = "none"  ## brassards / épaulières (clé de Data.ARMS, voir core/limbs.gd) ; "none" = pas de pièce
var legs: String = "none"  ## jambières / grèves (clé de Data.LEGS)
var arm_a: int = 0  ## armure courante des bras
var arm_l: int = 0  ## armure courante des jambes
var arms_q: int = 0  ## grades de ces deux pièces (voir ItemGrade)
var legs_q: int = 0

@export var level: int = 1
@export var xp: int = 0
@export var kills: int = 0
@export var pending: int = 0  ## promotions en attente
@export var wage: int = 0
var weapon_dur: int = -1  ## usure : durabilité restante de l'arme (-1 = neuve), 0 = ébréchée
var weapon_kills: int = 0  ## victimes de l'arme portée (armes à histoire seulement : voir core/legends.gd)
var shield_dur: int = -1  ## idem pour le bouclier (0 = brisé)
var weapon_q: int = 0  ## grade de l'arme portée (voir ItemGrade : -1 grossière, 0 correcte, 1 fine, 2 maîtresse)
var shield_q: int = 0
var head_q: int = 0
var body_q: int = 0
var quiver: int = -1  ## carquois : flèches / carreaux restants (-1 = plein), voir core/ammo.gd
var ammo_kind: String = "chasse"  ## type de munition du carquois (clé de Ammo.KINDS)
var upkeep: Dictionary = {}  ## entretien temporaire (arme aiguisée, haubert huilé), voir Upkeep : expire après N combats
var bag: Array = [{}, {}]  ## sac : Data.BAG_SLOTS emplacements d'armes / boucliers de rechange ({} = vide, sinon un objet de Loot)
var perks: Array[String] = []  ## talents (clés de Data.PERKS)
var perk_points: int = 0  ## points de talent à dépenser (1 par niveau gagné, voir core/perks.gd)
var injuries: Array = []  ## [{"id": clé de Data.INJURIES, "days_left": jours restants, -1 = permanente}]
var traits: Array[String] = []  ## traits de caractère (clés de Data.TRAITS, voir core/traits.gd) : tirés à la génération, jamais gagnés
var bonds: Dictionary = {}  ## relations : {id d'un autre homme -> valeur} (amis / rivaux, voir core/bonds.gd)
var backstory: String = ""  ## courte histoire de l'homme (tirée par core/backstory.gd ; vide pour les ennemis)
var goal: Dictionary = {}  ## objectif personnel {"kind","target","prog","done","rw"} (voir Backstory)
var hit_taken: bool = false  ## a encaissé un coup dans cette bataille (Brave, Rancunier)
var lucky_used: bool = false  ## Chanceux : la chance a déjà joué dans cette bataille

# --- État de combat ---
var hp: int = 50
var ap: int = 0
var fat: int = 0
var morale: int = 3
var dead: bool = false
var escaped: bool = false
var surrendered: bool = false
var shield_wall: bool = false
var waited: bool = false
var turn_round: int = 0
var hex: Vector2i = Vector2i.ZERO
var attacked_turn: bool = false  ## a déjà attaqué ce tour (talent Frappe vive)
var ammo: int = -1  ## projectiles restants (arme à munitions, -1 = sans objet)
var stunned: bool = false  ## étourdi : perdra des PA au début de son prochain tour
var exposed: bool = false  ## désarçonné : défenses réduites jusqu'à la fin de son prochain tour
var rooted: int = 0  ## tours restants sans pouvoir bouger (filet, piège)
var moved_cells: int = 0  ## cases parcourues ce tour (charge du cavalier de loup)
var tool_used: Dictionary = {}  ## outil -> lancers déjà faits dans cette bataille
var retreats: int = 0  ## replis déjà faits dans cette bataille (borne le comportement « blessé qui se replie »)
var riposte_round: int = -1  ## manche de sa dernière riposte (maîtrise de l'épée : une par manche)
var wall_round: int = -1  ## manche de sa dernière attaque de mur de lances
var statuses: Dictionary = {}  ## états de combat {id de StatusesData -> tours restants} : saignement, poison, brûlure, gel, ordres (jamais hors bataille)


static func alloc_id() -> int:
	var i: int = next_id
	next_id += 1
	return i


func weight() -> int:
	var w: int = int(Data.HEAD[head]["w"]) + int(Data.BODY[body]["w"]) + (int(shield_data()["w"]) if shield else 0) + Limbs.weight(self)
	if perks.is_empty():
		return w
	return maxi(0, w - Perks.weight_cut(self, w) - int(Perks.mfx(self, "weight_cut")))  ## Carapace, Maillons serrés


## Fiche de Data.FOE de l'ennemi ({} pour un homme de la compagnie ou un chariot).
func foe_data() -> Dictionary:
	return Data.FOE.get(foe_key, {})


## Grande créature (ogre, troll) : insensible au filet.
func is_big() -> bool:
	return bool(foe_data().get("big", false))


## PA de déplacement en moins par case (loups, cavaliers).
func swift() -> int:
	return int(foe_data().get("swift", 0))


func is_cart() -> bool:
	return immobile and sprite == "cart"


func has_perk(id: String) -> bool:
	return perks.has(id)


func has_injury(id: String) -> bool:
	for i in injuries:
		if str(i["id"]) == id:
			return true
	return false


## Attribut effectif : valeur de base + talents + blessures (la valeur de base n'est jamais modifiée).
func eff(k: String) -> int:
	var v: int = int(get(k))
	var light: bool = not perks.is_empty() and weight() <= Data.PERK_LIGHT_WEIGHT
	for p in perks:
		var pd: Dictionary = Data.PERKS.get(p, {})
		v += int(pd.get("stat", {}).get(k, 0))
		if shield_ok():
			v += int(pd.get("shield_stat", {}).get(k, 0))
		if light:
			v += int(pd.get("light_stat", {}).get(k, 0))
	if not perks.is_empty():
		v += Perks.family_stat(self, k)  ## maîtrises : seulement avec l'équipement de leur famille
	for i in injuries:
		v += int(Data.INJURIES.get(str(i["id"]), {}).get("fx", {}).get(k, 0))
	for tr in traits:
		var td: Dictionary = Data.TRAITS.get(tr, {})
		v += int(td.get("stat", {}).get(k, 0))
		if hit_taken:
			v += int(td.get("hit_stat", {}).get(k, 0))
	if exposed and (k == "melee_def" or k == "ranged_def"):
		v -= Data.EXPOSE_DEF
	if not statuses.is_empty() and (k == "melee_def" or k == "ranged_def"):
		v += Statuses.def_bonus(self)  ## ordre « Tenez la ligne »
	return v


## Poids qui pèse sur l'endurance et le déplacement (nul avec la maîtrise des plates).
func fat_weight() -> int:
	return 0 if not perks.is_empty() and Perks.mfx(self, "fat_weight_free") > 0.0 else weight()


func fat_max_eff() -> int:
	return eff("fat_max") - fat_weight()


func ini_eff() -> int:
	var w: int = weight()
	return eff("initiative") - w - (int(float(w) * Perks.mfx(self, "ini_heavy")) if not perks.is_empty() else 0) - fat - (Statuses.ini_penalty(self) if not statuses.is_empty() else 0)


func move_fat() -> int:
	return maxi(1, 2 + fat_weight() / 10 - (1 if has_perk("pied_sur") else 0) - (int(Perks.mfx(self, "move_fat_cut")) if not perks.is_empty() else 0))


func weapon_data() -> Dictionary:
	return Data.WPN[weapon]


func weapon_range() -> int:
	var r: int = int(Data.WPN[weapon]["rng"])
	if (uses_ammo() and ammo <= 0 and not has_quiver()) or out_of_ammo():
		return 1  ## plus de projectiles : on frappe au contact (javelots) ; un arc ou une arbalète vide ne tire plus du tout (CombatRules.can_attack)
	return r + int(Perks.mfx(self, "range")) if is_ranged() and not perks.is_empty() else r  ## Œil de lynx


## PA que coûte l'attaque (maîtrise : -N ; Frappe vive : -1 sur la première du tour).
func attack_ap() -> int:
	var c: int = int(Data.WPN[weapon]["ap"])
	if not perks.is_empty():
		c = maxi(1, c - int(Perks.mfx(self, "ap_cut")))
	return maxi(1, c - 1) if has_perk("frappe_vive") and not attacked_turn else c


func attack_fat() -> int:
	return maxi(0, int(Data.WPN[weapon]["fat"]) + Handedness.fat_extra(weapon) - (3 if has_perk("endurant") else 0) - (int(Perks.mfx(self, "fat_cut")) if not perks.is_empty() else 0))


## Mur de boucliers : PA et fatigue (Rempart les réduit).
func wall_ap() -> int:
	return maxi(1, 4 - (int(Perks.mfx(self, "wall_ap_cut")) if not perks.is_empty() else 0))


func wall_fat() -> int:
	return maxi(0, 10 - (int(Perks.mfx(self, "wall_fat_cut")) if not perks.is_empty() else 0))


func is_ranged() -> bool:
	return bool(Data.WPN[weapon]["ranged"])


func uses_ammo() -> bool:
	return Data.WPN[weapon].has("ammo") or has_quiver()


## L'arme tenue se charge dans un carquois (arc, arbalète : voir core/ammo.gd) ?
func has_quiver() -> bool:
	return Ammo.capacity(weapon) > 0


func quiver_cap() -> int:
	return Ammo.capacity(weapon)


## Carquois vide en bataille : tirer est impossible (`ammo` -1 = bataille non initialisée : illimité).
func out_of_ammo() -> bool:
	return has_quiver() and ammo == 0


## Pièces dans le carquois hors bataille (plein par défaut).
func quiver_now() -> int:
	var cap: int = quiver_cap()
	return cap if quiver < 0 else mini(quiver, cap)


## Recopie les munitions restantes de la bataille dans le carquois (à appeler avant de changer d'arme et en fin de bataille).
func sync_quiver() -> void:
	if has_quiver() and ammo >= 0:
		quiver = mini(ammo, quiver_cap())


## Appelé après un changement d'arme : un autre type de lanceur (arc -> arbalète) repart d'un carquois plein de munitions de chasse.
func on_weapon_changed(old_weapon: String) -> void:
	var a: String = Ammo.launcher_of(old_weapon)
	var b: String = Ammo.launcher_of(weapon)
	if a != "" and b != "" and a != b:
		quiver = -1
		ammo_kind = Ammo.DEFAULT_KIND
	ammo = full_ammo()


## Défenses du bouclier porté (type : voir core/shields.gd).
func shield_data() -> Dictionary:
	return Shields.data(shield_kind)


# --- Usure ---

func weapon_dur_max() -> int:
	var m: int = int(Data.WPN[weapon].get("dur", Data.WEAPON_DUR))
	return m if weapon_q == 0 else int(round(float(m) * ItemGrade.dur_mult(weapon_q)))


func shield_dur_max() -> int:
	var m: int = int(shield_data()["dur"])
	return m if shield_q == 0 else int(round(float(m) * ItemGrade.dur_mult(shield_q)))


## Multiplicateur de dégâts de l'arme portée : grade et arme aiguisée.
func grade_dmg_mult() -> float:
	return ItemGrade.dmg_mult(weapon_q) * Upkeep.edge_mult(self)


func weapon_wears() -> bool:
	return int(Data.WPN[weapon]["price"]) > 0


func weapon_dur_now() -> int:
	return weapon_dur_max() if weapon_dur < 0 else mini(weapon_dur, weapon_dur_max())


func shield_dur_now() -> int:
	return shield_dur_max() if shield_dur < 0 else mini(shield_dur, shield_dur_max())


func weapon_broken() -> bool:
	return weapon_wears() and weapon_dur_now() <= 0


## Bouclier porté et encore utilisable.
func shield_ok() -> bool:
	return shield and shield_dur_now() > 0


## Abîme l'arme de `n` points ; renvoie true si elle vient de s'ébrécher.
func wear_weapon(n: int) -> bool:
	if not weapon_wears() or n <= 0 or weapon_dur_now() <= 0:
		return false
	weapon_dur = maxi(0, weapon_dur_now() - n)
	return weapon_dur == 0


## Abîme le bouclier de `n` points ; renvoie true s'il vient de se briser.
func wear_shield(n: int) -> bool:
	if not shield or n <= 0 or shield_dur_now() <= 0:
		return false
	shield_dur = maxi(0, shield_dur_now() - n)
	return shield_dur == 0


func is_live() -> bool:
	return not dead and not escaped


func is_fighting() -> bool:
	return is_live() and morale > 0


func head_armor_max() -> int:
	var a: int = int(Data.HEAD[head]["a"])
	return a if head_q == 0 else int(round(float(a) * ItemGrade.armor_mult(head_q)))


func body_armor_max() -> int:
	var a: int = int(Data.BODY[body]["a"])
	return a if body_q == 0 else int(round(float(a) * ItemGrade.armor_mult(body_q)))


func arms_armor_max() -> int:
	return Limbs.armor_max(self, "arms")


func legs_armor_max() -> int:
	return Limbs.armor_max(self, "legs")


func reset_for_battle() -> void:
	hp = clampi(hp, 1, hp_max)
	ap = Data.AP_PER_TURN
	fat = 0
	morale = 3
	dead = false
	escaped = false
	surrendered = false
	shield_wall = false
	waited = false
	turn_round = 0
	attacked_turn = false
	ammo = full_ammo()
	stunned = false
	exposed = false
	hit_taken = false
	lucky_used = false
	rooted = 0
	moved_cells = 0
	tool_used = {}
	retreats = 0
	riposte_round = -1
	wall_round = -1
	statuses = {}


## Projectiles en début de bataille (-1 = arme sans munitions), talents compris.
func full_ammo() -> int:
	if has_quiver():
		return Ammo.ENEMY_AMMO if side == "e" else quiver_now()
	var base: int = int(Data.WPN[weapon].get("ammo", -1))
	return base + int(Perks.weapon_field(self, "ammo")) if base >= 0 else -1


## Copie profonde (utilisée pour envoyer la compagnie au combat sans toucher au camp).
func duplicate_unit() -> Unit:
	return Unit.from_dict(to_dict())


const _KEYS: Array[String] = [
	"id", "unit_name", "background", "side", "faction", "leader", "sprite", "xp_value", "foe_key", "immobile",
	"hp_max", "fat_max", "resolve", "initiative", "melee_skill", "ranged_skill", "melee_def", "ranged_def",
	"weapon", "shield", "shield_kind", "ammo_kind", "quiver", "head", "body", "arm_h", "arm_b", "weapon_dur", "weapon_kills", "shield_dur", "level", "xp", "kills", "pending", "wage", "hp",
]


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for k in _KEYS:
		d[k] = get(k)
	d["perks"] = perks.duplicate()
	d["perk_points"] = perk_points
	d["injuries"] = injuries.duplicate(true)
	d["bag"] = bag.duplicate(true)
	d["traits"] = traits.duplicate()
	d["bonds"] = bonds.duplicate()
	d["backstory"] = backstory
	d["goal"] = goal.duplicate(true)
	ItemGrade.write_unit(self, d)  ## grades de l'équipement et entretien (clés absentes = défaut)
	Limbs.write_unit(self, d)  ## bras et jambes (clés absentes = pas de pièce)
	return d


static func from_dict(d: Dictionary) -> Unit:
	var u := Unit.new()
	for k in _KEYS:
		if not d.has(k):
			continue
		var v: Variant = d[k]
		match typeof(u.get(k)):  # le JSON rend tous les nombres en float
			TYPE_INT:
				v = int(v)
			TYPE_BOOL:
				v = bool(v)
			TYPE_STRING:
				v = str(v)
		u.set(k, v)
	u.shield_kind = Shields.normalize(u.shield_kind)  # ancienne sauvegarde ou clé inconnue : bouclier rond
	u.ammo_kind = Ammo.normalize_kind(u.ammo_kind)
	u.perks.assign(d.get("perks", []))
	var refund: int = Perks.migrate(u)  ## clés disparues : remplacées, ou point rendu
	if d.has("perk_points"):
		u.perk_points = int(d["perk_points"]) + refund
	else:  # ancienne sauvegarde : un point par niveau gagné qui n'a pas de talent
		u.perk_points = maxi(0, Perks.points_for_level(u.level) - u.perks.size())
	u.bag = Unit.clean_bag(d.get("bag", []))
	u.bonds = Bonds.clean(d.get("bonds", {}))
	if d.has("traits"):
		for k in d["traits"]:
			if Data.TRAITS.has(str(k)):
				u.traits.append(str(k))
	elif u.side == "p":
		Traits.migrate(u)  # ancienne sauvegarde : l'homme reçoit ses traits
	for i in d.get("injuries", []):
		u.injuries.append({"id": str(i["id"]), "days_left": int(i["days_left"])})
	u.backstory = str(d.get("backstory", ""))
	var g: Variant = d.get("goal", {})
	if typeof(g) == TYPE_DICTIONARY and (g as Dictionary).has("kind") and (g as Dictionary).has("target"):
		u.goal = (g as Dictionary).duplicate(true)
	ItemGrade.read_unit(u, d)
	Limbs.read_unit(u, d)
	if u.side == "p":
		Backstory.ensure(u)  # ancienne sauvegarde : histoire et objectif tirés de l'id, sans toucher à l'aléa de la partie
	return u


## Sac lu dans une sauvegarde : toujours Data.BAG_SLOTS entrées, objets valides (arme ou bouclier) ou {}.
static func clean_bag(raw: Variant) -> Array:
	var out: Array = []
	for i in Data.BAG_SLOTS:
		var it: Variant = raw[i] if typeof(raw) == TYPE_ARRAY and i < (raw as Array).size() else {}
		if typeof(it) == TYPE_DICTIONARY and Loot.is_valid(it) and (str(it["kind"]) == "weapon" or str(it["kind"]) == "shield" or str(it["kind"]) == "tool"):
			out.append(Loot.clean(it))
		else:
			out.append({})
	return out


## État de combat (en plus des attributs) pour sauvegarder une bataille en cours.
func combat_dict() -> Dictionary:
	var d: Dictionary = to_dict()
	d.merge({
		"ap": ap, "fat": fat, "morale": morale, "dead": dead, "escaped": escaped, "shield_wall": shield_wall,
		"waited": waited, "turn_round": turn_round, "attacked_turn": attacked_turn, "ammo": ammo, "stunned": stunned, "exposed": exposed, "q": hex.x, "r": hex.y,
		"hit_taken": hit_taken, "lucky_used": lucky_used,
		"rooted": rooted, "moved_cells": moved_cells, "tool_used": tool_used.duplicate(), "retreats": retreats,
		"riposte_round": riposte_round, "wall_round": wall_round,
	})
	if not statuses.is_empty():
		d["statuses"] = statuses.duplicate()  ## clé absente = aucun état
	if surrendered:
		d["surrendered"] = true
	return d


static func from_combat_dict(d: Dictionary) -> Unit:
	var u: Unit = Unit.from_dict(d)
	u.ap = int(d.get("ap", 0))
	u.fat = int(d.get("fat", 0))
	u.morale = int(d.get("morale", 3))
	u.dead = bool(d.get("dead", false))
	u.escaped = bool(d.get("escaped", false))
	u.surrendered = bool(d.get("surrendered", false))
	u.shield_wall = bool(d.get("shield_wall", false))
	u.waited = bool(d.get("waited", false))
	u.turn_round = int(d.get("turn_round", 0))
	u.attacked_turn = bool(d.get("attacked_turn", false))
	u.ammo = int(d.get("ammo", u.full_ammo()))
	u.stunned = bool(d.get("stunned", false))
	u.exposed = bool(d.get("exposed", false))
	u.hit_taken = bool(d.get("hit_taken", false))
	u.lucky_used = bool(d.get("lucky_used", false))
	u.rooted = int(d.get("rooted", 0))
	u.moved_cells = int(d.get("moved_cells", 0))
	u.retreats = int(d.get("retreats", 0))
	u.riposte_round = int(d.get("riposte_round", -1))
	u.wall_round = int(d.get("wall_round", -1))
	u.statuses = Statuses.clean(d.get("statuses", {}))
	for k in d.get("tool_used", {}):
		u.tool_used[str(k)] = int(d["tool_used"][k])
	u.hex = Vector2i(int(d.get("q", 0)), int(d.get("r", 0)))
	return u
