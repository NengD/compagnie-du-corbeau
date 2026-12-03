extends RefCounted
## Viabilité des départs : aucune partie ne doit se vider toute seule dans les premiers jours (régression : « Compagnie de nobles » avait
## 191 couronnes de solde par jour pour 150 en caisse, la compagnie désertait dès le jour 2 et disparaissait au jour 6).
var t


func _game(seed_value: int, opts: Dictionary) -> Node:
	var g: Node = t.new_game(seed_value)
	g.new_game(seed_value, "normal", opts)
	g.autosave = false
	g.random_events = false
	return g


func test_chaque_depart_laisse_une_semaine_de_solde() -> void:
	for sc in [""] + Array(ScenariosData.ORDER):
		var g: Node = _game(31, {} if sc == "" else {"scenario": sc})
		var jours: float = float(g.gold) / maxf(1.0, float(g.wages()))
		t.check(jours >= 7.0, "départ « %s » : au moins 7 jours de solde en caisse (%.1f)" % [sc if sc != "" else "libre", jours])


func test_aucune_desertion_pendant_les_cinq_premiers_jours_de_route() -> void:
	for sc in [""] + Array(ScenariosData.ORDER):
		var g: Node = _game(32, {} if sc == "" else {"scenario": sc})
		var hommes: int = g.roster.size()
		var pv: int = 0
		for m in g.roster:
			pv += m.hp
		g.location = ""
		for i in 5:
			g.advance_time(1.0)
		var pv2: int = 0
		for m in g.roster:
			pv2 += m.hp
		t.eq(g.roster.size(), hommes, "départ « %s » : personne ne déserte en 5 jours de route" % (sc if sc != "" else "libre"))
		t.check(pv2 >= pv, "départ « %s » : aucun PV perdu sur la route sans événement (%d -> %d)" % [sc if sc != "" else "libre", pv, pv2])
		t.check(not g.game_over, "départ « %s » : pas de fin de partie en 5 jours" % (sc if sc != "" else "libre"))


func test_avertissement_caisse_presque_vide() -> void:
	var g: Node = _game(33, {})
	g.location = ""
	g.gold = g.wages() + 5  # de quoi payer aujourd'hui, pas demain
	g.advance_time(1.0)
	var texte: String = " ".join(PackedStringArray(g.news))  # les nouvelles les plus récentes sont en tête (4 gardées)
	t.check(texte.contains("La caisse ne couvrira pas"), "avertissement avant la première désertion")
	t.eq(g.roster.size(), 5, "aucune désertion le jour de l'avertissement")
	g.advance_time(1.0)
	t.check(g.roster.size() < 5, "sans argent le lendemain, un homme part (règle d'origine conservée)")
