@tool
class_name MapBakeStep extends RefCounted

#Base contract for one bake step. A subclass sets its fields in _init; the runner fills step_name and stage from the file.
#Keys name a Baked/ file, a source file as "src/<file>" or an in-memory product; "dir/*" matches any "dir/" key.

var step_name: StringName = &""
var stage: int = 0
var inputs: PackedStringArray = PackedStringArray()
var outputs: PackedStringArray = PackedStringArray()
var modifies: PackedStringArray = PackedStringArray()
#Inputs that may be absent; a present one still orders the step after its producer.
var optional: PackedStringArray = PackedStringArray()
#True only for the terrain mesher trio, BakeChunkMerge and BakeBudgetCheck.
var run_last: bool = false


#Inputs, then optional inputs.
func needs() -> PackedStringArray:
	return inputs + optional


#Every key the step reads: inputs, optional inputs and the keys it modifies in place.
func reads() -> PackedStringArray:
	return needs() + modifies


func run(ctx: MapBakeContext) -> bool:
	return ctx.fail("%s does not override run" % step_name)
