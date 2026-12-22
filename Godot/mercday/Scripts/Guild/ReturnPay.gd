class_name ReturnPay

#What a merc held away is owed and how it is settled on return. Withheld wages leave the bank as payroll when
#the merc comes back, even below zero; an owed bonus share left the bank at settlement, so it only clears.

const KIND_BACKPAY: String = "backpay"
const KIND_BONUS: String = "bonus"
const LABEL_BACKPAY: String = "%s - Backpay"
const LINE_BACKPAY: String = "RETURN PAY: %s %d notes backpay for %s (%s)"
const LINE_BONUS: String = "RETURN PAY: %s %d notes bonus share from %s (%s)"
#The source named for an amount the item list does not cover.
const SOURCE_UNLISTED: String = "earlier service"


#Raises backpay or bonus_owed by amount and lists the item with its source.
static func owe(merc: MercenaryData, source: String, kind: String, amount: int) -> void:
	if merc == null or amount <= 0:
		return
	if kind == KIND_BACKPAY:
		merc.backpay += amount
	else:
		merc.bonus_owed += amount
	merc.owed_items.append({"source": source, "kind": kind, "amount": amount})


#Pays the backpay as one payroll debit, clears both amounts and returns one line per source item, each capped
#at what is still owed of its kind; occasion names the return. Nothing owed pays nothing, so a second settle is free.
static func settle(merc: MercenaryData, occasion: String) -> Array[String]:
	var lines: Array[String] = []
	if merc == null or (merc.back_owed() <= 0 and merc.owed_items.is_empty()):
		return lines
	var left: Dictionary = {KIND_BACKPAY: maxi(merc.backpay, 0), KIND_BONUS: maxi(merc.bonus_owed, 0)}
	for item: Dictionary in merc.owed_items:
		var kind: String = KIND_BACKPAY if String(item.get("kind", "")) == KIND_BACKPAY else KIND_BONUS
		var amount: int = mini(int(item.get("amount", 0)), int(left[kind]))
		if amount <= 0:
			continue
		left[kind] = int(left[kind]) - amount
		lines.append(_line(merc, kind, String(item.get("source", "")), amount, occasion))
	for kind: String in [KIND_BACKPAY, KIND_BONUS]:
		if int(left[kind]) > 0:
			lines.append(_line(merc, kind, "", int(left[kind]), occasion))
	GameState.charge(merc.backpay, GameState.REASON_PAYROLL, LABEL_BACKPAY % merc.merc_name)
	clear(merc)
	return lines


#Drops both amounts and the item list unpaid.
static func clear(merc: MercenaryData) -> void:
	if merc == null:
		return
	merc.backpay = 0
	merc.bonus_owed = 0
	merc.owed_items.clear()


static func _line(merc: MercenaryData, kind: String, source: String, amount: int, occasion: String) -> String:
	var named: String = source if source != "" else SOURCE_UNLISTED
	var text: String = LINE_BACKPAY if kind == KIND_BACKPAY else LINE_BONUS
	return text % [merc.merc_name, amount, named, occasion]
