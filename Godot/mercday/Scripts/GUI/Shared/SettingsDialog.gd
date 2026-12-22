class_name SettingsDialog extends ModalDialog
#The settings window: a tab row (Graphics, Audio, Configuration and, in game, Game Menu) over one scrolling page of
#SettingRows per tab, built from SettingDefs.ROWS. A pick or a slider move stores and saves at once through
#GameSettings, and every row redraws on GameSettings.setting_changed. Restore defaults resets the open tab; Done, the
#close X, Esc and a backdrop click close the window. The window only emits the Game Menu requests; the owner asks
#and leaves.

const VIEW_DISTANCE_LABELS: PackedStringArray = ["Low", "Medium", "High", "Maximum"]
const ROW_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/SettingRow.tscn")
const GAME_MENU_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/GameMenuTab.tscn")
const BOX_HEIGHT: float = 616.0
const TABS: Array[StringName] = [&"graphics", &"audio", &"configuration"]
const GAME_MENU: StringName = &"game_menu"
const TAB_LABELS: Dictionary = {graphics = "Graphics", audio = "Audio", configuration = "Configuration",
	game_menu = "Game Menu"}
const TAB_ICONS: Dictionary = {graphics = "monitor", audio = "speaker", configuration = "customize",
	game_menu = "guild_banner"}
const IN_GAME_TEXT: String = "Opened in game"
const MAIN_MENU_TEXT: String = "Main menu"
const MOVED_TEXT: String = "Moved MercDay to monitor %d"
const CLAMPED_TEXT: String = "Size clamped to %dx%d to fit monitor %d"
const CUSTOM_SIZE_TITLE: String = "Custom size"
const CUSTOM_SIZE_LIMIT: int = 16
const GROUP_CAPTION: String = "Plays at %d%%"

@export var strip_path: NodePath
@export var pages_path: NodePath
@export var banner_path: NodePath
@export var restore_path: NodePath
@export var place_path: NodePath
@export var entry_path: NodePath

var in_game: bool = false
var strip: TabStrip = null
var banner: NoticeBanner = null
var restore_button: BevelButton = null
var entry: TextEntryDialog = null

var _pages: Control = null
var _place: Label = null
var _page_of: Dictionary = {}
var _rows: Dictionary = {}
var _game_menu: GameMenuTab = null


func _ready() -> void:
	super()
	box.custom_minimum_size.y = BOX_HEIGHT
	strip = get_node(strip_path) as TabStrip
	_pages = get_node(pages_path) as Control
	banner = get_node(banner_path) as NoticeBanner
	restore_button = get_node(restore_path) as BevelButton
	_place = get_node(place_path) as Label
	entry = get_node(entry_path) as TextEntryDialog
	for tab: StringName in TABS:
		_page_of[tab] = _make_page(tab)
	_game_menu = GAME_MENU_SCENE.instantiate() as GameMenuTab
	_pages.add_child(_game_menu)
	_page_of[GAME_MENU] = _game_menu
	strip.tab_changed.connect(show_tab)
	restore_button.pressed.connect(_on_restore)
	entry.done.connect(_on_custom_size)
	GameSettings.setting_changed.connect(refresh_rows.unbind(2))
	_build_strip()


#Shows the window on tab; in_game adds the Game Menu tab.
func open_on(tab: StringName = &"graphics", open_in_game: bool = false) -> void:
	if open_in_game != in_game:
		in_game = open_in_game
		_build_strip()
	_place.text = IN_GAME_TEXT if in_game else MAIN_MENU_TEXT
	_fill_display_choices()
	refresh_rows()
	_game_menu.refresh()
	show_tab(tab if tab_keys().has(tab) else TABS[0])
	if not is_open():
		present()


func open_settings() -> void:
	open_on(&"graphics", false)


func tab_keys() -> Array[StringName]:
	var keys: Array[StringName] = TABS.duplicate()
	if in_game:
		keys.append(GAME_MENU)
	return keys


func show_tab(tab: StringName) -> void:
	if not tab_keys().has(tab):
		return
	strip.set_active(tab)
	for k: StringName in _page_of:
		(_page_of[k] as Control).visible = k == tab
	restore_button.visible = tab != GAME_MENU


func active_tab() -> StringName:
	return strip.active_key()


func tab_button(tab: StringName) -> TabButton:
	return strip.button(tab)


func page(tab: StringName) -> Control:
	return _page_of.get(tab) as Control


func row(key: StringName) -> SettingRow:
	return _rows.get(key) as SettingRow


func rows_of(tab: StringName) -> Array[SettingRow]:
	var out: Array[SettingRow] = []
	for def: Dictionary in SettingDefs.ROWS:
		if def.tab == tab:
			out.append(_rows[def.key] as SettingRow)
	return out


func game_menu() -> GameMenuTab:
	return _game_menu if in_game else null


func water_quality_dropdown() -> OptionDropdown:
	return _dropdown(&"water")


func quality_dropdown() -> OptionDropdown:
	return _dropdown(&"terrain")


func light_quality_dropdown() -> OptionDropdown:
	return _dropdown(&"light_q")


func particles_dropdown() -> OptionDropdown:
	return _dropdown(&"par_a")


func view_distance_dropdown() -> OptionDropdown:
	return _dropdown(&"view_distance")


func weather_dropdown() -> OptionDropdown:
	return _dropdown(&"atm_q")


func ambience_volume_slider() -> PixelSlider:
	return _slider(&"mapa")


func music_volume_slider() -> PixelSlider:
	return _slider(&"music")


#Esc closes an open drop-down first, then the size entry, then the window.
func press_close() -> void:
	for r: SettingRow in _rows.values():
		if r.dropdown != null and r.dropdown.popup_open():
			r.dropdown.close_popup()
			return
	if entry.is_open():
		entry.press_cancel()
		return
	super()


#Redraws every row from GameSettings.
func refresh_rows() -> void:
	for def: Dictionary in SettingDefs.ROWS:
		var r: SettingRow = _rows.get(def.key) as SettingRow
		if r == null:
			continue
		r.show_value(GameSettings.value(def.key))
		if def.kind == &"volume":
			r.set_caption(volume_caption(def))


static func volume_caption(def: Dictionary) -> String:
	if def.parent == &"":
		return ""
	return GROUP_CAPTION % roundi(GameSettings.effective_volume(def.key) * 100.0)


func _build_strip() -> void:
	var keys: Array[StringName] = tab_keys()
	var labels: Array[String] = []
	var icons: Array[String] = []
	for k: StringName in keys:
		labels.append(TAB_LABELS[k])
		icons.append(Icons.pick(TAB_ICONS[k], ""))
	strip.keys = keys
	strip.labels = labels
	strip.icon_ids = icons
	strip.label_always = icons.has("")
	strip.build()


func _make_page(tab: StringName) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = String(tab)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 2)
	scroll.add_child(list)
	for def: Dictionary in SettingDefs.ROWS:
		if def.tab != tab:
			continue
		var r: SettingRow = ROW_SCENE.instantiate() as SettingRow
		list.add_child(r)
		r.setup(def, _depth(def))
		r.picked.connect(_on_picked)
		r.caret_toggled.connect(_on_caret.unbind(2))
		_rows[def.key] = r
	return scroll


static func _depth(def: Dictionary) -> int:
	var d: int = 0
	var up: Dictionary = SettingDefs.row(def.parent)
	while not up.is_empty():
		d += 1
		up = SettingDefs.row(up.parent)
	return d


func _dropdown(key: StringName) -> OptionDropdown:
	var r: SettingRow = row(key)
	return r.dropdown if r != null else null


func _slider(key: StringName) -> PixelSlider:
	var r: SettingRow = row(key)
	return r.slider if r != null else null


#Monitor options from DisplayConfig.monitors(); resolution options Maximum, the presets that fit and Custom. Headless
#the monitor list holds the stored index only.
func _fill_display_choices() -> void:
	var monitor: int = int(GameSettings.value(&"monitor"))
	var screens: Array[Dictionary] = []
	for m: Dictionary in DisplayConfig.monitors():
		var s: Vector2i = m.size
		screens.append({key = StringName(str(m.index)), value = int(m.index),
			label = "%d, %s, %dx%d" % [int(m.index) + 1, m.name, s.x, s.y]})
	if screens.is_empty():
		screens.append({key = StringName(str(monitor)), value = monitor, label = str(monitor + 1)})
	row(&"monitor").set_choices(screens)
	var sizes: Array[Dictionary] = [{key = &"maximum", value = Vector2i.ZERO, label = "Maximum"}]
	var stored: Vector2i = GameSettings.value(&"resolution")
	var listed: bool = stored == Vector2i.ZERO
	for s: Vector2i in DisplayConfig.sizes_for(monitor):
		sizes.append(_size_option(s))
		listed = listed or s == stored
	if not listed:
		sizes.append(_size_option(stored))
	sizes.append({key = &"custom", label = "Custom"})
	row(&"resolution").set_choices(sizes)


static func _size_option(s: Vector2i) -> Dictionary:
	var text: String = "%dx%d" % [s.x, s.y]
	return {key = StringName(text), value = s, label = text}


func _on_picked(key: StringName, v: Variant) -> void:
	if key == &"resolution" and v is StringName and v == &"custom":
		var now: Vector2i = GameSettings.value(&"resolution")
		entry.open(CUSTOM_SIZE_TITLE, "" if now == Vector2i.ZERO else "%dx%d" % [now.x, now.y], CUSTOM_SIZE_LIMIT)
		refresh_rows()
		return
	GameSettings.set_value(key, v)
	if key == &"monitor":
		_fill_display_choices()
		banner.flash(MOVED_TEXT % (int(v) + 1), banner.tint)
	refresh_rows()


func _on_custom_size(text: String) -> void:
	var monitor: int = int(GameSettings.value(&"monitor"))
	var asked: Vector2i = DisplayConfig.parse_size(text)
	var size: Vector2i = DisplayConfig.clamp_size(asked, monitor)
	GameSettings.set_value(&"resolution", size)
	_fill_display_choices()
	refresh_rows()
	if size != asked:
		banner.flash(CLAMPED_TEXT % [size.x, size.y, monitor + 1], GuiColors.AMBER)


func _on_restore() -> void:
	GameSettings.restore_defaults(active_tab())
	_fill_display_choices()
	refresh_rows()


#A row shows when every parent row above it is open.
func _on_caret() -> void:
	for r: SettingRow in _rows.values():
		var up: Dictionary = SettingDefs.row(r.def.parent)
		var shown: bool = true
		while shown and not up.is_empty():
			shown = (_rows[up.key] as SettingRow).expanded
			up = SettingDefs.row(up.parent)
		r.visible = shown
