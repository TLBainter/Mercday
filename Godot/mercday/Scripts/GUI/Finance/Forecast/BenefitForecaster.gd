class_name BenefitForecaster
extends ExpenseForecaster
#Benefits paid to mercs on top of their wages: the per-contract bonuses, grouped by ledger reason. With no
#history it forecasts nothing.


func reasons() -> Array[String]:
	return [GameState.REASON_BONUS]


func group_of(row: TransactionData) -> String:
	return row.reason
