class_name TeamMember extends Resource

#One merc sent on a contract: who they are, the role label they carry and their contract match.

const SAVE_SKIP: Array[StringName] = []

@export var merc_uid: int = 0
@export var role: String = ""
@export var match: float = 0.0
