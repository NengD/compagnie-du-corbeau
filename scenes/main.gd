extends Control
## Racine du jeu : menu principal, en-tête de la compagnie, puis bascule entre ville, carte et bataille
## (fondu enchaîné court entre les écrans), menu pause.

const CAMP_SCENE := preload("res://scenes/camp/camp.tscn")
const BATTLE_SCENE := preload("res://scenes/battle/battle.tscn")
const MAP_SCENE := preload("res://scenes/map/map_screen.tscn")
const FADE_TIME: float = 0.12  ## durée de chaque moitié du fondu (≈ 0,25 s au total)

var _header: Control
var _content: VBoxContainer
var _values: Dictionary = {}
var _actions: HBoxContainer
var _confirm_new: bool = false
var _company_open: bool = false
var _last_town: String = ""  ## dernier lieu dont l'arrivée a été illustrée (TownArrival)
var _in_menu: bool = false
var _menu: MainMenu
var _banner_view: BannerView
var _title_label: RichTextLabel
var _margin: MarginContainer
var _root_box: VBoxContainer
var _key_labels: Array = []
var _compact: bool = false
var _toast: AchievementToast
var _pause_modal: ModalOverlay
var _fade: ColorRect
var _fade_tween: Tween
var _fading_out: bool = false
var _pending: Callable
var _booted: bool = false
var _mode_label: Label  ## « Mode fer » et progression du scénario (en-tête)
var _scenario_screen: bool = false  ## l'écran de fin de scénario est affiché


func _ready() -> void:
	theme = GameTheme.get_theme()
	RenderingServer.set_default_clear_color(GameTheme.BG)
	var bg := ColorRect.new()
	bg.color = GameTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	_margin = margin
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := UiKit.vbox(12)
	_root_box = root
	FitBox.add_to(margin, root, true)
	_header = _build_header()
	root.add_child(_header)
	_content = UiKit.vbox(0)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_content)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(GameTheme.BG, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	layer.add_child(_fade)
	add_child(Tutorial.new())
	_toast = AchievementToast.new()
	add_child(_toast)
	Game.achievement_unlocked.connect(_toast.show_achievement)
	Game.save_failed.connect(_on_save_failed)

	Game.changed.connect(_update_header)
	Game.changed.connect(_check_scenario_end)
	Game.location_changed.connect(_on_screen_change)
	Game.battle_started.connect(_on_battle_started)
	Game.battle_finished.connect(_on_screen_change)
	Game.battle_finished.connect(_on_battle_finished_summary)
	Settings.changed.connect(_apply_battle_speed)
	if Game.roster.is_empty():
		_show_menu()  # lancement : le menu principal décide (Continuer / Nouvelle partie / Charger…)
	else:
		_enter_game()  # une partie est déjà en mémoire (tests, rechargement)
	_booted = true
	_update_header()
	if Game.roster.is_empty() and BootScreen.should_show():  # écran de lancement par-dessus le menu
		var boot_layer := CanvasLayer.new()
		boot_layer.layer = 200
		add_child(boot_layer)
		var boot := BootScreen.new()
		boot.finished.connect(boot_layer.queue_free)
		boot_layer.add_child(boot)


func _exit_tree() -> void:
	_cancel_fade()
	if _toast != null and Game.achievement_unlocked.is_connected(_toast.show_achievement):
		Game.achievement_unlocked.disconnect(_toast.show_achievement)
	if Game.save_failed.is_connected(_on_save_failed):
		Game.save_failed.disconnect(_on_save_failed)
	if Game.changed.is_connected(_update_header):
		Game.changed.disconnect(_update_header)
	if Game.changed.is_connected(_check_scenario_end):
		Game.changed.disconnect(_check_scenario_end)
	if Game.location_changed.is_connected(_on_screen_change):
		Game.location_changed.disconnect(_on_screen_change)
	if Game.battle_started.is_connected(_on_battle_started):
		Game.battle_started.disconnect(_on_battle_started)
	if Game.battle_finished.is_connected(_on_screen_change):
		Game.battle_finished.disconnect(_on_screen_change)
	if Game.battle_finished.is_connected(_on_battle_finished_summary):
		Game.battle_finished.disconnect(_on_battle_finished_summary)
	if Settings.changed.is_connected(_apply_battle_speed):
		Settings.changed.disconnect(_apply_battle_speed)


func _on_save_failed(reason: String) -> void:
	if is_instance_valid(_toast):
		_toast.show_notice("Sauvegarde impossible", reason)


func _on_battle_started() -> void:
	_go(_show_battle.bind(false))


func _on_battle_finished_summary() -> void:
	SummaryScreen.open(self, Game.last_battle_report)


# --- Fondu entre écrans ---

## Exécute `fn` (changement d'écran) derrière un fondu enchaîné. Sans délai quand BattleScreen.speed == 0 (tests).
func _go(fn: Callable) -> void:
	if not _booted or BattleScreen.speed <= 0.0 or not is_inside_tree():
		_cancel_fade()
		fn.call()
		return
	_pending = fn
	if _fading_out:
		return
	_fading_out = true
	if _fade_tween != null:
		_fade_tween.kill()
	_fade.visible = true
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, FADE_TIME)
	_fade_tween.tween_callback(_apply_pending)
	_fade_tween.tween_property(_fade, "color:a", 0.0, FADE_TIME)
	_fade_tween.tween_callback(func() -> void: _fade.visible = false)


func _apply_pending() -> void:
	_fading_out = false
	var f: Callable = _pending
	_pending = Callable()
	if f.is_valid():
		f.call()


func _cancel_fade() -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	_fading_out = false
	_pending = Callable()
	_fade.visible = false
	_fade.color.a = 0.0


func _on_screen_change() -> void:
	_go(_route)


func _apply_battle_speed() -> void:
	if BattleScreen.speed > 0.0:  # 0 = mode test sans délai : on n'y touche pas
		BattleScreen.speed = Settings.battle_speed_factor()


# --- En-tête ---

func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HeaderPanel"
	var row := UiKit.hbox(22)
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size = Vector2(330, 0)
	title.add_theme_font_override("normal_font", GameTheme.title_font())
	title.add_theme_font_size_override("normal_font_size", 34)
	title.text = "Compagnie du [color=#b03a2e]Corbeau[/color]"
	_banner_view = BannerView.new(Game.banner, Vector2(26, 38))
	_banner_view.tooltip_text = "Bannière de la compagnie (onglet Compagnie)"
	row.add_child(_banner_view)
	_title_label = title
	row.add_child(title)
	_title_label.mouse_filter = Control.MOUSE_FILTER_PASS  # reçoit l'info-bulle de difficulté
	for key in ["Jour", "Couronnes", "Renom", "Solde/jour"]:
		var pair := UiKit.hbox(5)
		var k := UiKit.label(key.to_upper(), 12, GameTheme.MUTE)
		_key_labels.append(k)
		k.size_flags_vertical = Control.SIZE_SHRINK_END
		pair.add_child(k)
		var v := UiKit.label("0", 17, GameTheme.GOLD, true)
		pair.add_child(v)
		_values[key] = v
		row.add_child(pair)
	_mode_label = UiKit.label("", 13, GameTheme.GOLD)  # scénario en cours (progression) et mode fer
	_mode_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_mode_label)
	row.add_child(UiKit.spacer())
	_actions = UiKit.hbox(6)
	row.add_child(_actions)
	panel.add_child(row)
	return panel


## En-tête compact (écran de la carte) : une seule ligne basse, nom de la compagnie en petit, marges réduites pour que la
## carte occupe presque tout l'écran. Hors de la carte, le grand titre et les marges d'origine reviennent.
func set_compact_header(on: bool) -> void:
	if on == _compact and _title_label != null and _margin != null:
		return
	_compact = on
	if _margin == null or _title_label == null:
		return
	var m: int = 8 if on else 16
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, m)
	_root_box.add_theme_constant_override("separation", 4 if on else 12)
	_title_label.add_theme_font_size_override("normal_font_size", 19 if on else 34)
	_title_label.custom_minimum_size = Vector2(0 if on else 330, 0)
	_banner_view.custom_minimum_size = Vector2(16, 24) if on else Vector2(26, 38)
	_banner_view.size = _banner_view.custom_minimum_size
	for k in _key_labels:
		(k as Label).add_theme_font_size_override("font_size", 11 if on else 12)
	for v in _values.values():
		(v as Label).add_theme_font_size_override("font_size", 15 if on else 17)
	var panel: PanelContainer = _header as PanelContainer
	if on:
		var head := GameTheme.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, Vector4(0, 0, 0, 3))
		head.border_color = GameTheme.LINE
		head.border_width_bottom = 1
		panel.add_theme_stylebox_override("panel", head)
	else:
		panel.remove_theme_stylebox_override("panel")
	_update_header()


func _update_header() -> void:
	_banner_view.set_banner(Game.banner)
	_title_label.text = "Compagnie du [color=#b03a2e]Corbeau[/color]" if Game.company_name == Data.COMPANY_NAME_DEFAULT else "[color=#ece1c9]%s[/color]" % Game.company_name.replace("[", "[lb]")
	_title_label.tooltip_text = "Difficulté : %s (fixée à la création de la partie)" % Difficulty.label(Game.difficulty)
	_values["Jour"].text = str(Game.day)
	(_values["Jour"] as Label).tooltip_text = "Difficulté : %s" % Difficulty.label(Game.difficulty)
	_values["Couronnes"].text = str(Game.gold)
	_values["Renom"].text = str(Game.renown)
	_values["Solde/jour"].text = str(Game.wages())
	_update_mode_label()
	for c in _actions.get_children():
		_actions.remove_child(c)
		c.queue_free()
	if Game.battle != null or _in_menu:
		return
	if _confirm_new:
		_actions.add_child(UiKit.sub("Tout effacer ?"))
		var yes := UiKit.button("Oui, recommencer", "pri", true)
		yes.pressed.connect(func() -> void:
			_confirm_new = false
			DifficultyPanel.open(self, _start_new_game)
			_update_header())
		_actions.add_child(yes)
		var no := UiKit.button("Non", "", true)
		no.pressed.connect(func() -> void:
			_confirm_new = false
			_update_header())
		_actions.add_child(no)
	else:
		var b := UiKit.button("Nouvelle partie", "ghost", true)
		b.pressed.connect(func() -> void:
			_confirm_new = true
			_update_header())
		_actions.add_child(b)
		var menu_b := UiKit.button("Menu", "", true)
		menu_b.tooltip_text = "Pause (Échap)"
		menu_b.pressed.connect(_open_pause)
		_actions.add_child(menu_b)


## Mode fer et suivi du scénario, à droite des chiffres de l'en-tête.
func _update_mode_label() -> void:
	var parts: Array[String] = []
	var tips: Array[String] = []
	if Ironman.is_on(Game.extras):
		parts.append("⛓ " + Ironman.LABEL)
		tips.append(Ironman.HINT)
	var sc: String = Scenarios.summary(Game.extras, Game.scenario_context())
	if sc != "":
		parts.append(sc)
		tips.append(str(Scenarios.data(Scenarios.active(Game.extras)).get("rule", "")))
	_mode_label.text = "   ".join(parts)
	_mode_label.tooltip_text = "\n".join(tips)
	_mode_label.visible = not parts.is_empty() and not Game.roster.is_empty()


## Une victoire ou une défaite de scénario vient de tomber : on passe par l'écran de fin (hors bataille et menu).
func _check_scenario_end() -> void:
	if Scenarios.end_pending(Game.extras) and not _scenario_screen and not _in_menu and Game.battle == null and not Game.game_over:
		_go(_route)


# --- Écrans ---

func _clear_content() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()


## Choisit l'écran selon l'état : ville, carte ou fiche de compagnie (la bataille a son propre signal).
## Synchrone ; sans effet tant que le menu principal est affiché.
func _route() -> void:
	if Game.battle != null or _in_menu:
		return
	_clear_content()
	set_compact_header(false)
	_scenario_screen = false
	if Scenarios.end_pending(Game.extras) and not Game.game_over:
		_scenario_screen = true
		var sc_end := ScenarioEndScreen.new()
		sc_end.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc_end.action.connect(func(what: String) -> void:
			Scenarios.acknowledge(Game.extras)
			_scenario_screen = false
			Game.save()
			if what == "free":
				_go(_route)
			else:
				_go(_show_menu))
		_content.add_child(sc_end)
	elif Game.ending_pending() and not Game.game_over:
		var ending := EndingScreen.new()
		ending.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ending.action.connect(func(what: String) -> void:
			if what == "free":
				Game.continue_free()
				_go(_route)
			else:
				Game.continue_free()  # la partie reste jouable si on la recharge
				Game.save()
				_go(_show_menu))
		_content.add_child(ending)
	elif Game.game_over or Game.location != "":
		_company_open = false
		_add_camp("town")
		Tutorial.hint("town")
		if Game.location != _last_town:
			_last_town = Game.location
			var sd: Dictionary = Game.world.settlement_by_id(Game.location) if Game.world != null else {}
			if not sd.is_empty():
				TownArrival.show_over(self, str(sd["name"]), BattleScreen.speed)
	elif _company_open:
		_add_camp("company")
		Tutorial.hint("company")
	else:
		set_compact_header(true)  # la carte prend presque tout l'écran
		var m: MapScreen = MAP_SCENE.instantiate()
		_content.add_child(m)
		m.company_requested.connect(func() -> void:
			_company_open = true
			_go(_route))
		Tutorial.hint("map")
	_update_header()


func _add_camp(mode: String) -> void:
	var camp: Camp = CAMP_SCENE.instantiate()
	camp.mode = mode
	if mode == "company":
		camp.closed.connect(func() -> void:
			_company_open = false
			_go(_route))
	_content.add_child(camp)


func _show_battle(resumed: bool) -> void:
	_in_menu = false
	_header.visible = true
	set_compact_header(false)
	_clear_content()
	_apply_battle_speed()
	var screen: BattleScreen = BATTLE_SCENE.instantiate()
	_content.add_child(screen)
	screen.start(Game.battle, resumed)
	Tutorial.hint("battle")
	_update_header()


## Entre dans la partie en mémoire : reprend la bataille en cours ou affiche ville / carte.
func _enter_game() -> void:
	_in_menu = false
	_header.visible = true
	_company_open = false
	if Game.battle != null:
		_show_battle(true)
	else:
		_route()
	_update_header()


# --- Menu principal ---

func _show_menu() -> void:
	_wipe_ironman_if_over()
	_cancel_pause()
	_in_menu = true
	Tutorial.hide_card()
	Sfx.music("menu")
	_header.visible = false
	set_compact_header(false)
	_clear_content()
	_menu = MainMenu.new()
	_menu.action.connect(_on_menu_action)
	_menu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(_menu)
	_update_header()


## Point d'entrée unique d'une nouvelle partie (menu principal ET en-tête) : difficulté (déjà choisie), puis « Départ » (partie libre ou
## scénario, mode fer), puis l'étape « Votre compagnie » (nom, bannière), puis même tutoriel, même fondu. `opts` vide = l'étape
## « Départ » n'a pas encore eu lieu ; les étapes d'écran sont sautées en tests (BattleScreen.speed == 0).
func _start_new_game(level: String, opts: Dictionary = {}) -> void:
	if BattleScreen.speed <= 0.0 or not is_inside_tree():
		_begin_new_game(level, {}, opts)
		return
	if opts.is_empty():
		ScenarioPanel.open(self, func(picked: Dictionary) -> void: _start_new_game(level, picked),
			func() -> void: DifficultyPanel.open(self, _start_new_game, level))
		return
	CompanySetup.open(self, func(setup: Dictionary) -> void: _begin_new_game(level, setup, opts),
		func() -> void: ScenarioPanel.open(self, func(picked: Dictionary) -> void: _start_new_game(level, picked),
			func() -> void: DifficultyPanel.open(self, _start_new_game, level), opts))


func _begin_new_game(level: String, setup: Dictionary, opts: Dictionary = {}) -> void:
	Game.new_game(-1, level, opts)
	if not setup.is_empty():
		Game.set_company_identity(setup)
	if not Settings.tutorial_seen:
		Tutorial.start()  # première partie : le tutoriel accompagne les premiers écrans
	_company_open = false
	_go(_enter_game)


func _on_menu_action(what: String) -> void:
	match what:
		"continue":
			if Game.load_save():
				_go(_enter_game)
		"new":
			DifficultyPanel.open(self, _start_new_game)
		"load":
			var p: SlotsPanel = SlotsPanel.open(self, false, func() -> void: _go(_enter_game))
			p.modal.tree_exited.connect(func() -> void:
				if is_instance_valid(_menu) and _menu.is_inside_tree():
					_menu.refresh())
		"achievements":
			AchievementsScreen.open(self)
		"codex":
			CodexScreen.open(self)
		"options":
			OptionsPanel.open(self)
		"quit":
			get_tree().quit()


## Mode fer : la compagnie est anéantie et l'écran de fin a été vu (on quitte pour le menu) -> la sauvegarde disparaît.
func _wipe_ironman_if_over() -> void:
	if Ironman.should_wipe(Game.extras, Game.game_over):
		Game.delete_slot(0)


# --- Mode de navigation (clavier / souris) ---

## Mémorise le dernier type d'entrée (voir UiKit.kb_mode) ; au premier Tab / flèche / Entrée sans focus, place le focus sur le premier bouton
## de la fenêtre au premier plan (ou de l'écran courant) pour que le clavier suffise à naviguer.
func _track_input_mode(event: InputEvent) -> void:
	if event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		UiKit.kb_mode = false
		return
	if not (event is InputEventKey and event.pressed):
		return
	var k: int = (event as InputEventKey).keycode
	if not [KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE].has(k):
		return
	UiKit.kb_mode = true
	if Game.battle != null or get_viewport().gui_get_focus_owner() != null:
		return
	if k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
		return  # sans focus, Espace / Entrée gardent leur sens habituel (fin de tour, etc.)
	var top: Node = _top_modal_layer()
	if top == null and not _in_menu and Game.location == "" and not _company_open and not Game.game_over:
		return  # sur la carte hors modale : Tab et flèches pilotent la carte et la caméra
	if UiKit.focus_first(top if top != null else _content):
		get_viewport().set_input_as_handled()


## Dernière fenêtre modale ouverte (calque 50), null s'il n'y en a pas.
func _top_modal_layer() -> Node:
	var found: Node = null
	for c in get_children():
		if c is CanvasLayer and (c as CanvasLayer).layer == 50:
			found = c
	return found


# --- Pause (Échap) ---

func _input(event: InputEvent) -> void:
	_track_input_mode(event)
	if event is InputEventKey and event.pressed and not event.echo and Keybinds.matches(event, "codex") and CodexScreen.can_open(self):
		CodexScreen.open(self)  # touche F1 : encyclopédie (partout, hors saisie de texte et autre fenêtre)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and Keybinds.matches(event, "inventory"):
		_open_inventory()  # touche I : inventaire (hors menu, bataille et fenêtres ouvertes)
		return
	if event is InputEventKey and event.pressed and not event.echo and Keybinds.matches(event, "journal") and not _in_menu and Game.battle == null and not Game.game_over and not Game.roster.is_empty() and _count_modals(self) == 0 and not (get_viewport().gui_get_focus_owner() is LineEdit):
		ChronicleScreen.open(self)  # touche J : journal de campagne et mémorial
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	if _in_menu or Game.battle != null:
		return
	if _pause_modal == null and not get_tree().get_nodes_in_group("map_overlay_open").is_empty() and _count_modals(self) == 0:
		return  # tiroir « Détails » ou légende ouverts : la carte les referme d'abord
	if _pause_modal != null:
		if _count_modals(self) <= 1:
			_cancel_pause()
			get_viewport().set_input_as_handled()
		return
	if _count_modals(self) > 0:
		return
	if Game.location == "" and Game.world != null and not Game.world.path.is_empty():
		return  # la carte s'en sert pour arrêter le voyage
	_open_pause()
	get_viewport().set_input_as_handled()


func _open_inventory() -> void:
	if _in_menu or Game.battle != null or Game.game_over or Game.ending_pending() or _count_modals(self) > 0:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	InventoryScreen.open(self)
	get_viewport().set_input_as_handled()


func _count_modals(n: Node) -> int:
	var total: int = 0
	if n is ModalOverlay:
		total += 1
	for c in n.get_children():
		total += _count_modals(c)
	return total


func _cancel_pause() -> void:
	Sfx.paused(false)
	if _pause_modal != null:
		_pause_modal.close()
		_pause_modal = null


func _open_pause() -> void:
	if _pause_modal != null or _in_menu or Game.battle != null:
		return
	Sfx.paused(true)
	_pause_modal = ModalOverlay.open(self, 360)
	var box: VBoxContainer = _pause_modal.content
	box.add_child(UiKit.title("Pause", 34))
	var resume := UiKit.button("Reprendre", "pri")
	resume.pressed.connect(_cancel_pause)
	box.add_child(resume)
	var saves := UiKit.button("Sauvegarder / Charger" if not Ironman.is_on(Game.extras) else "Sauvegarder / Charger (mode fer : indisponible)")
	saves.disabled = Ironman.is_on(Game.extras)
	saves.pressed.connect(func() -> void: SlotsPanel.open(self, true, func() -> void:
		_cancel_pause()
		_go(_enter_game)))
	box.add_child(saves)
	var opts := UiKit.button("Options")
	opts.pressed.connect(func() -> void: OptionsPanel.open(self))
	var codex := UiKit.button("Encyclopédie (F1)")
	codex.pressed.connect(func() -> void: CodexScreen.open(self))
	box.add_child(codex)
	var achv := UiKit.button("Succès et statistiques")
	achv.pressed.connect(func() -> void: AchievementsScreen.open(self))
	box.add_child(achv)
	box.add_child(opts)
	var quit := UiKit.button("Retour au menu principal", "ghost")
	quit.pressed.connect(func() -> void:
		Game.save()
		_go(_show_menu))
	box.add_child(quit)
