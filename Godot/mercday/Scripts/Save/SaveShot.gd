class_name SaveShot

#The slot picture: the viewport scaled to WIDTH by HEIGHT, as PNG bytes.

const WIDTH: int = 320
const HEIGHT: int = 180


#{w, h, png} of the viewport, or {} when the display server draws nothing.
static func capture(viewport: Viewport) -> Dictionary:
	if viewport == null or DisplayServer.get_name() == "headless":
		return {}
	var image: Image = viewport.get_texture().get_image()
	if image == null or image.is_empty():
		return {}
	image.convert(Image.FORMAT_RGB8)
	image.resize(WIDTH, HEIGHT, Image.INTERPOLATE_BILINEAR)
	return {"w": WIDTH, "h": HEIGHT, "png": image.save_png_to_buffer()}
