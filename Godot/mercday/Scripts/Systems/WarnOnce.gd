class_name WarnOnce

#Keys already reported this run; callers prefix their own name so keys never collide.
static var _seen: Dictionary = {}


#Pushes the warning the first time a key is met and reports whether it fired.
static func warn(key: String, text: String) -> bool:
	if _seen.has(key):
		return false
	_seen[key] = true
	push_warning(text)
	return true
