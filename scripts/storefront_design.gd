extends RefCounted
## Original retail environments. Theme geometry is independent of Plex data,
## catalog layout, artwork quality and the user's UI accent preferences.
const OPTIONS := ["neighborhood", "superstore", "retro neon", "millennium"]
const TITLES := {
	"neighborhood": "Neighborhood Video",
	"superstore": "Video Superstore",
	"retro neon": "Retro Neon",
	"millennium": "Millennium Video"
}
const DESCRIPTIONS := {
	"neighborhood": "Classic warm wood, plum carpet and familiar neighborhood fixtures.",
	"superstore": "Bright blue carpet, cream end panels, black wire baskets and a broad retail marquee.",
	"retro neon": "Dark violet carpet, electric pink and mint strips, and an illuminated arcade-era facade.",
	"millennium": "Cool slate flooring, silver fixtures and a clean early-2000s glass-front shop."
}
# Only architectural paint is varied. Brand colors and case art remain independent.
const FINISHES := {
	"superstore": {"carpet": "carpet_blue", "wall": Color("eae3ce"), "upper": Color("dcc69d"),
		"panel": Color("e0d4bc"), "metal": Color("272e36"), "fixture": Color("f8f3e5"),
		"band": Color("254967"), "accent": Color("e7ba66"), "glazing": Color("708e9b"),
		"facade": Color("d9c7a4"), "fascia": Color("315779"), "window": Color("7697a6")},
	"retro neon": {"carpet": "carpet_neon", "wall": Color("352b4e"), "upper": Color("51365d"),
		"panel": Color("52445e"), "metal": Color("272331"), "fixture": Color("f4e4f7"),
		"band": Color("412c54"), "accent": Color("ff71b6"), "glazing": Color("62577e"),
		"facade": Color("36254b"), "fascia": Color("4b3261"), "window": Color("796c9b")},
	"millennium": {"carpet": "carpet_slate", "wall": Color("dbe3e3"), "upper": Color("b7c9ce"),
		"panel": Color("d0d9de"), "metal": Color("6f7c88"), "fixture": Color("eaf5ff"),
		"band": Color("365c66"), "accent": Color("6dd0d0"), "glazing": Color("789ea9"),
		"facade": Color("c6d0d2"), "fascia": Color("3e6570"), "window": Color("84a9b2")}
}
static func finish(design: String, key: String, fallback: Variant) -> Variant:
	return FINISHES.get(design, {}).get(key, fallback)
