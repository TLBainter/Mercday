class_name MapCardAtlas extends RefCounted
#Card atlas: one slot per key, each slot a row of frames walk cells then rest_frames rest cells; released slots go on
#a free list and fill again first. source(key) returns an Array of Image frames in that order; each frame is resized to
#cell_size once at slot fill (nearest). A source with rest images supplies exactly frames walk images before them; a
#source of frames images or fewer is all walk frames. A walk cell past the last source frame repeats it; a rest cell
#with no source rest frame takes frame 0.

#Most slots held at once; acquire returns -1 past it.
var capacity: int = 64
var cell_size: Vector2i = Vector2i(16, 18)
var frames: int = 4
var rest_frames: int = 1
#Slots per atlas row.
var columns: int = 16
#Callable(key) -> Array of Image.
var source: Callable = Callable()
var _slots: Dictionary = {}
var _free: PackedInt32Array = PackedInt32Array()
var _next: int = 0
var _image: Image = null
var _texture: ImageTexture = null


func texture() -> ImageTexture:
	if _texture == null:
		_texture = ImageTexture.create_from_image(_atlas_image())
	return _texture


func image() -> Image:
	return _atlas_image()


#Slot of key, filling a new one from source on first use; -1 when every slot is held.
func acquire(key: Variant) -> int:
	if _slots.has(key):
		return int(_slots[key])
	var slot: int = -1
	if not _free.is_empty():
		slot = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
	elif _next < capacity:
		slot = _next
		_next += 1
	if slot < 0:
		return -1
	_slots[key] = slot
	_fill(slot, key)
	return slot


func release(key: Variant) -> void:
	if not _slots.has(key):
		return
	_free.append(int(_slots[key]))
	_slots.erase(key)


func slot_of(key: Variant) -> int:
	return int(_slots.get(key, -1))


#The key held in slot; null for a free or out of range slot.
func key_of(slot: int) -> Variant:
	for key: Variant in _slots:
		if int(_slots[key]) == slot:
			return key
	return null


#Fills every held slot again from source.
func refill() -> void:
	for key: Variant in _slots:
		_fill(int(_slots[key]), key)


func held() -> int:
	return _slots.size()


func free_slots() -> PackedInt32Array:
	return _free


#Top left texel of frame f in slot.
func cell_origin(slot: int, f: int) -> Vector2i:
	return Vector2i(((slot % columns) * stride() + f) * cell_size.x, int(slot / float(columns)) * cell_size.y)


#Cells per slot: the walk frames and the rest frames.
func stride() -> int:
	return maxi(frames, 1) + maxi(rest_frames, 0)


func _atlas_image() -> Image:
	if _image == null:
		var rows: int = maxi(1, ceili(float(capacity) / float(columns)))
		_image = Image.create_empty(columns * stride() * cell_size.x, rows * cell_size.y, false, Image.FORMAT_RGBA8)
	return _image


func _fill(slot: int, key: Variant) -> void:
	var img: Image = _atlas_image()
	var cell: Rect2i = Rect2i(Vector2i.ZERO, cell_size)
	var srcs: Array = source.call(key) if source.is_valid() else []
	for f: int in stride():
		var at: Vector2i = cell_origin(slot, f)
		img.fill_rect(Rect2i(at, cell_size), Color(0, 0, 0, 0))
		if srcs.is_empty():
			continue
		var frame: Image = srcs[_source_index(f, srcs.size())] as Image
		if frame == null or frame.is_empty():
			continue
		var c: Image = frame.duplicate() as Image
		if c.get_format() != Image.FORMAT_RGBA8:
			c.convert(Image.FORMAT_RGBA8)
		if c.get_size() != cell_size:
			c.resize(cell_size.x, cell_size.y, Image.INTERPOLATE_NEAREST)
		img.blit_rect(c, cell, at)
	if _texture != null:
		_texture.update(img)


#Source frame for cell f: its own frame when present, else the last walk frame for a walk cell and frame 0 for a rest cell.
func _source_index(f: int, count: int) -> int:
	if f < count:
		return f
	return mini(f, count - 1) if f < maxi(frames, 1) else 0
