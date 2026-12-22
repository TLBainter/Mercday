class_name LoaderStub extends Control

#Target scene for loader tests: two build steps that each report half their work and hold until released.

signal held(row: StringName)

const ROWS: Array[StringName] = [&"ld_campaign", &"ld_restore"]
const HOLD_FRACTION: float = 0.5

#Steps the test has let go; the step at index i holds while released is i or less.
var released: int = 0


func build_steps() -> Array[LoadStep]:
	var steps: Array[LoadStep] = []
	for i: int in ROWS.size():
		steps.append(LoadStep.of(ROWS[i], _hold.bind(i)))
	return steps


func _hold(pace: LoadPace, index: int) -> void:
	pace.report(HOLD_FRACTION)
	held.emit(ROWS[index])
	while released <= index and pace.driven and not pace.stopped:
		await pace.frame()
