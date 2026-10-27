class_name CrewGlyphs

#The Odd Job note atom: the atlas note icon tinted to the asked colour and scaled by whole art
#pixels; Icons keeps the cache.


static func note(color: Color, scale: int = 1) -> ImageTexture:
	return Icons.tinted("note", color, scale, true)
