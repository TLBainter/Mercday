class_name LoanFixtures
extends RefCounted

#The loan books the loan and finance suites share: a fresh campaign with 1000 notes,
#two running loans, two closed ones and four offers.

const MONEY: int = 1000
#The ids the fixture loans take from FinanceManager.FIRST_LOAN_ID, in the order seed_fixture adds them.
const LOAN_1: int = 203
const LOAN_2: int = 204
const CLOSED_1: int = 205
const CLOSED_2: int = 206
const NEW_LOAN: int = 207
const OFFER_1: int = 101
const OFFER_2: int = 102
const OFFER_3: int = 103
const OFFER_4: int = 104
#The fixture offers: what was asked, what came back and the hours each still stands.
const FIXTURE_OFFERS: Array[Dictionary] = [
	{"id": OFFER_1, "lender": "Lender 1", "amount": 1500, "rate": 0.08, "term": 6, "first_due": 2,
		"team": [3], "odds": 71, "outcome": "exact", "approved": true, "offer_amount": 1500,
		"offer_rate": 0.08, "offer_term": 6, "offer_first_due": 2, "hours": 90},
	{"id": OFFER_2, "lender": "Lender 2", "amount": 1000, "rate": 0.12, "term": 6, "first_due": 2,
		"team": [3, 8], "odds": 83, "outcome": "better", "approved": true, "offer_amount": 1200,
		"offer_rate": 0.1, "offer_term": 6, "offer_first_due": 3, "hours": 30},
	{"id": OFFER_3, "lender": "Lender 3", "amount": 4000, "rate": 0.25, "term": 12, "first_due": 3,
		"team": [5], "odds": 34, "outcome": "worse", "approved": false, "offer_amount": 2800,
		"offer_rate": 0.29, "offer_term": 12, "offer_first_due": 1, "hours": 8},
	{"id": OFFER_4, "lender": "Lender 4", "amount": 2000, "rate": 0.14, "term": 12, "first_due": 2,
		"team": [], "odds": 58, "outcome": "exact", "approved": true, "offer_amount": 2000,
		"offer_rate": 0.14, "offer_term": 12, "offer_first_due": 2, "hours": 60},
]


static func fresh() -> void:
	TestFixtures.new_game()
	set_money(MONEY)
	NotificationCenter.reset()
	FinanceManager.reset()


#A fresh campaign holding the fixture books: two running loans, two closed ones and four offers.
static func fresh_seeded() -> void:
	fresh()
	seed_fixture()


#Loan 1 is taken today and bills on the day bill_day_from gives (the 2nd); loan 2 is pinned to the 15th.
#Offers outside their last day are announced the way a landed offer is; 103 is left to escalate.
static func seed_fixture() -> void:
	var first: LoanData = TestFixtures.add_loan("Lender 1", 2000, 0.08, 12, -1, LoanLogic.FIRST_DUE_MIN)
	first.paid = 4
	var second: LoanData = TestFixtures.add_loan("Lender 2", 800, 0.12, 6, 15, LoanLogic.FIRST_DUE_MIN)
	second.paid = 1
	var full: LoanData = TestFixtures.add_loan("Lender 2", 600, 0.12, 6, -1, LoanLogic.FIRST_DUE_MIN)
	full.paid = 6
	FinanceManager._close_loan(full, "Paid in Full", 672)
	var early: LoanData = TestFixtures.add_loan("Lender 1", 1200, 0.08, 12, -1, LoanLogic.FIRST_DUE_MIN)
	early.paid = 7
	FinanceManager._close_loan(early, "Paid Off Early", 1263)
	var now: int = CampaignClock.now()
	for source: Dictionary in FIXTURE_OFFERS:
		FinanceManager.offers.append(FinanceManager._make_offer(int(source["id"]), source,
			now + int(source["hours"]) * CampaignClock.MINUTES_PER_HOUR))
	for source: Dictionary in FIXTURE_OFFERS:
		if float(source["hours"]) > FinanceManager.OFFER_URGENT_HOURS:
			FinanceManager._push_offer(int(source["id"]))
	FinanceManager.offers_changed.emit()
	FinanceManager.loans_changed.emit()


static func set_money(amount: int) -> void:
	if GameState.bank_notes > amount:
		GameState.spend(GameState.bank_notes - amount)
	elif GameState.bank_notes < amount:
		GameState.refund(amount - GameState.bank_notes)


#Moves the clock and hands the new minute to the manager, the way process_until does.
static func tick_at(minute: int) -> void:
	CampaignClock.advance_to(minute)
	FinanceManager.tick(CampaignClock.now())


static func uids(count: int) -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in GameState.mercs:
		if out.size() >= count:
			break
		out.append(merc.merc_uid)
	return out


static func request(lender: String, team: Array[int], per: int) -> Dictionary:
	var calc: Dictionary = FinanceManager.request_calc(lender,
		FinanceManager.fair_draft(lender), team)
	return {"lender": lender, "amount": int(calc["amount"]), "rate": float(calc["rate"]),
		"term": int(calc["months"]), "first_due": int(calc["first_due"]), "team": team,
		"odds": int(calc["odds"]), "per": per}
