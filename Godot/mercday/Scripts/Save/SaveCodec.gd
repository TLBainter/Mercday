class_name SaveCodec

#One Dictionary to one encrypted file: version u16, body length u32, var_to_bytes of the data with objects never
#allowed, then zero bytes up to a multiple of 16 so the engine checksum covers every stored byte.
#The key is held in the build, so saves stay portable; it stops casual edits, not a determined reader.

const VERSION := 1
const _KEY_TEXT := "mercday save container key"
const _HEAD := 6


static func write(path: String, data: Dictionary) -> String:
	return store(path, pack(data))


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open_encrypted(path, FileAccess.READ, _key())
	if file == null:
		return {}
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	return unpack(bytes)


static func pack(data: Dictionary) -> PackedByteArray:
	var body: PackedByteArray = var_to_bytes(data)
	var bytes := PackedByteArray()
	bytes.resize(_HEAD)
	bytes.encode_u16(0, VERSION)
	bytes.encode_u32(2, body.size())
	bytes.append_array(body)
	bytes.resize(bytes.size() + posmod(-bytes.size(), 16))
	return bytes


#Refuses a version newer than this build or below 1; an older one decodes as written.
static func unpack(bytes: PackedByteArray) -> Dictionary:
	var version: int = head_version(bytes)
	if version < 1 or version > VERSION:
		return {}
	var length: int = bytes.decode_u32(2)
	if length == 0 or _HEAD + length > bytes.size():
		return {}
	var value: Variant = bytes_to_var(bytes.slice(_HEAD, _HEAD + length))
	return value if value is Dictionary else {}


#The container version at byte 0, or -1 when the bytes are shorter than the head.
static func head_version(bytes: PackedByteArray) -> int:
	if bytes.size() < _HEAD:
		return -1
	return bytes.decode_u16(0)


#The container version of a file on disk, or -1 when it is missing, does not open or is shorter than the head.
static func stored_version(path: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var file: FileAccess = FileAccess.open_encrypted(path, FileAccess.READ, _key())
	if file == null:
		return -1
	var bytes: PackedByteArray = file.get_buffer(_HEAD)
	file.close()
	return head_version(bytes)


#Writes packed bytes through the encrypted file mode; FileAccess only, so a worker thread may call it.
static func store(path: String, bytes: PackedByteArray) -> String:
	var file: FileAccess = FileAccess.open_encrypted(path, FileAccess.WRITE, _key())
	if file == null:
		return ""
	var stored: bool = file.store_buffer(bytes)
	file.close()
	if not stored:
		return ""
	return FileAccess.get_sha256(path)


static func _key() -> PackedByteArray:
	return _KEY_TEXT.sha256_buffer()
