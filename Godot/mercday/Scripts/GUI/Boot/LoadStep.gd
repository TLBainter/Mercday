class_name LoadStep
extends RefCounted

#One slice of build work that runs behind the loading screen. row is the Loading.tsv id the bar names while the slice runs;
#consecutive steps with one row share that row's part of the bar. work is called as work(pace: LoadPace), may await
#pace.frame(), and is whole once it returns.

var row: StringName = &""
var work: Callable = Callable()


static func of(row_id: StringName, work_call: Callable) -> LoadStep:
	var step: LoadStep = LoadStep.new()
	step.row = row_id
	step.work = work_call
	return step
