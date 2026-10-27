class_name LoanOfferBody extends VBoxContainer

#The body of a loan offer row: the offer amount with a coin note glyph and its terms, then the
#time left to accept. The hours come from the live finance layer, never from the snapshot, so a
#stale row hides its countdown instead of lying about it.

const GLYPH_COLOR: Color = GuiColors.CREAM
const TERMS_COLOR: Color = GuiColors.SKY
const URGENT_COLOR: Color = GuiColors.RED
const HOURS_PER_DAY: int = 24

@export var amount_label_path: NodePath = ^"AmountRow/AmountLabel"
@export var note_glyph_path: NodePath = ^"AmountRow/NoteGlyph"
@export var gap_path: NodePath = ^"AmountRow/Gap"
@export var terms_label_path: NodePath = ^"AmountRow/TermsLabel"
@export var remaining_label_path: NodePath = ^"RemainingLabel"

var _amount: Label = null
var _glyph: TextureRect = null
var _terms: Label = null
var _remaining: Label = null
var _row: NotificationData = null


func _ready() -> void:
	_amount = get_node(amount_label_path) as Label
	_glyph = get_node(note_glyph_path) as TextureRect
	_terms = get_node(terms_label_path) as Label
	_remaining = get_node(remaining_label_path) as Label
	#A STOP spacer inside the row would drop its hover and replay it on the way back.
	(get_node(gap_path) as Control).mouse_filter = MOUSE_FILTER_IGNORE
	_glyph.texture = CrewGlyphs.note(GLYPH_COLOR)
	_refresh()


func apply(data: NotificationData) -> void:
	_row = data
	_refresh()


func amount_text() -> String:
	if _row == null:
		return ""
	return TransactionData.grouped(int(_row.snap.get("offer_amount", 0)))


#"R% - T months" with the rate as a whole percent; the term falls back to the accepted loan term.
func terms_text() -> String:
	if _row == null:
		return ""
	var rate: int = roundi(float(_row.snap.get("offer_rate", 0.0)) * 100.0)
	var term: int = int(_row.snap.get("offer_term", 0))
	if term <= 0:
		term = int(_row.snap.get("term", 0))
	return "%d%% - %d months" % [rate, term]


#Hours left according to the live finance layer; 0.0 with no row.
func hours_left() -> float:
	if _row == null:
		return 0.0
	return FinanceManager.hours_left(_row.trigger_id)


#True only while the offer is still live: the manager still holds the offer row and its hours are above 0.0.
func remaining_visible() -> bool:
	if _row == null:
		return false
	if FinanceManager.offer(_row.trigger_id).is_empty():
		return false
	return hours_left() > 0.0


func remaining_text() -> String:
	if not remaining_visible():
		return ""
	var whole: int = roundi(hours_left())
	var days: int = int(whole / float(HOURS_PER_DAY))
	var rest: int = whole % HOURS_PER_DAY
	var day_word: String = "Day" if days == 1 else "Days"
	var hour_word: String = "Hour" if rest == 1 else "Hours"
	return "%d %s, %d %s to accept" % [days, day_word, rest, hour_word]


func remaining_color() -> Color:
	if _row != null and _row.urgency == NotificationData.Urgency.URGENT:
		return URGENT_COLOR
	return TERMS_COLOR


func _refresh() -> void:
	_amount.text = amount_text()
	_terms.text = terms_text()
	_remaining.visible = remaining_visible()
	_remaining.text = remaining_text()
	_remaining.add_theme_color_override("font_color", remaining_color())
