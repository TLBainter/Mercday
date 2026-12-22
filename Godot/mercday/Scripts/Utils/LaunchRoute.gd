class_name LaunchRoute
extends RefCounted

#Which scene a launch opens first: the game for a flagged launch or a pending request, else the title.

const GAME_SCENE: String = "res://Scenes/GUI/HUD/GameHUD.tscn"
const TITLE_SCENE: String = "res://Scenes/GUI/Menu/TitleMenu.tscn"
const LOADING_SCENE: String = "res://Scenes/GUI/Boot/LoadingScreen.tscn"


static func scene_for(flagged: bool, mode: StringName) -> String:
	return GAME_SCENE if flagged or mode != &"dev" else TITLE_SCENE


static func first_scene() -> String:
	return scene_for(HarnessHook.has_user_flags(), GameSession.peek()["mode"])


#True when the loading screen can skip its bar: a flagged launch with no new or load request pending.
static func direct() -> bool:
	return direct_for(HarnessHook.has_user_flags(), GameSession.peek()["mode"])


static func direct_for(flagged: bool, mode: StringName) -> bool:
	return flagged and mode == &"dev"
