class_name Deck
## Whether this is a Steam Deck, which has a small screen and a small graphics chip.

const CHIPS := ["vangogh", "custom gpu 0405", "custom gpu 0932"] # as Linux names them; Proton passes that on

const TEXT := 1.3 # how much larger to write and draw everything over the picture
const SLOW := 28.0 # frames a second. Many players hold the Deck at 30 or 40 to save the battery

static var found := _look()


static func here() -> bool:
	return found


## Steam says so to every game that it starts. SteamDeck=0 or 1 in a game's launch options decides it by hand.
static func _look() -> bool:
	if OS.has_environment("SteamDeck"):
		return OS.get_environment("SteamDeck") == "1"
	var chip := RenderingServer.get_video_adapter_name().to_lower()
	return CHIPS.any(func(name: String) -> bool: return name in chip)


## The game runs from the same files as a Linux program and, through Proton, as a Windows one.
static func way_of_running() -> String:
	if OS.get_name() == "Linux":
		return "Linux version"
	return "Windows version" + (" through Proton" if OS.has_environment("STEAM_COMPAT_DATA_PATH") else "")
