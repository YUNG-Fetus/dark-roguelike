class_name Dream
extends RefCounted
## How far the dream has seeped into the world, shown only through tone.
## The player never sees a number. Home.dream (0 to 100) is saved and only ever rises or falls
## a little; the tier below decides how plainly people talk.
##
##   tier 0  plain      people speak straight
##   tier 1  uneasy     small wrong details creep in
##   tier 2  strange    people repeat, drift and name things they should not know
##   tier 3  dreaming   speech slips, names blur, the world answers itself

const TIER_AT := [0.0, 20.0, 45.0, 70.0]

## How much each thing pushes the dream (tuned so Chapter One ends around tier 2).
const PER_QUEST := 6.0
const PER_FALL := 2.0
const PER_EXPEDITION := 3.0

const WHISPERS_1 := [
	"Somewhere behind you a door closes. You are alone in the room.",
	"For a moment the words seem to arrive before the mouth moves.",
	"The light is the right colour, but it comes from the wrong side.",
	"You are sure you have stood in exactly this spot before.",
]
const WHISPERS_2 := [
	"Say it again. Say it the way you said it last time.",
	"Someone is counting under their breath. You are not sure who.",
	"You were here before the village was.",
	"The name you were about to use is not yours.",
	"It is quiet. It was always going to be quiet.",
]
const WHISPERS_3 := [
	"the well remembers the water it was dug for",
	"you are not being spoken to. you are being recited.",
	"nine, nine, nine. the count keeps starting over.",
	"wake up wake up wake up it is only the first morning",
	"he has your hands. she has your hands. everyone has your hands.",
	"the dream is not asleep. you are the part of it that is.",
]


static func tier() -> int:
	var t := 0
	for i in TIER_AT.size():
		if Home.dream >= TIER_AT[i]:
			t = i
	return t


## Push the dream. Called when a quest ends, you fall, or you come home from the crypt.
static func add(amount: float) -> void:
	Home.dream = clampf(Home.dream + amount, 0.0, 100.0)


## Pick the wording for the current tier. Later versions may be left out ("") to reuse the one before.
static func pick(plain: String, uneasy := "", strange := "", dreaming := "") -> String:
	var options := [plain, uneasy, strange, dreaming]
	var t := tier()
	while t > 0 and options[t] == "":
		t -= 1
	return options[t]


## A line about the crypt, standing in for the old seep meter. The player reads the mood, not a number.
static func crypt_mood(seep: float) -> String:
	if seep < 33.0:
		return "The air below is cold and still."
	if seep < 67.0:
		return "The walls seem to breathe a little. The torches lean toward you."
	return "The stone is warm and wet. Something hums in the walls, and it knows your name."


## Rewrite a line of speech for the current tier. This only adds to the text. It never removes or
## garbles the facts a player needs (who to see, where to go, what a choice costs).
static func warp(text: String, who := "") -> String:
	var t := tier()
	if t == 0 or text == "":
		return text
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text) + Home.deaths * 7919          # same words each time you open the same page
	var out := text
	if t >= 2:
		out = _decorate(out, rng, t)
	var chance: float = [0.0, 0.3, 0.6, 0.9][t]
	if rng.randf() < chance:
		var pool: Array = [WHISPERS_1, WHISPERS_1, WHISPERS_2, WHISPERS_3][t]
		var line: String = pool[rng.randi() % pool.size()]
		out += "\n\n[i][color=%s]%s[/color][/i]" % [["", "#8a8aa8", "#b088d8", "#e070c0"][t], line]
	return out


static func _decorate(text: String, rng: RandomNumberGenerator, t: int) -> String:
	var out := text
	# Names and places blur.
	if t == 2:
		if rng.randf() < 0.5 and out.count("Embervale") == 1:
			out = out.replace("Embervale", "Embervale (it was a different Embervale)")
	else:
		out = out.replace("Embervale", "Embervale, Embervale")
		out = out.replace("Aldric", "Aldric, or whoever is wearing him")
		out = out.replace("the Dreamer", "the one dreaming this")
	# A sentence is said twice.
	var sentences := out.split(". ", false)
	if sentences.size() >= 2:
		var i := rng.randi() % (sentences.size() - 1)
		var s := sentences[i]
		if s.length() < 90 and not "[" in s and not "(" in s:
			sentences[i] = s + ". [color=#8a7aa8]" + s.get_slice(" ", 0).to_lower() + "...[/color] " + s.substr(s.find(" ") + 1)
			out = ". ".join(sentences)
	return out


## The name over a dialogue box. At the deepest tier people forget who they are.
static func warp_name(who: String) -> String:
	if who == "" or tier() < 3:
		return who
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(who) + Home.deaths
	return who if rng.randf() < 0.6 else who + " (or someone with their voice)"


## Colour of the dialogue box border and the screen tint for the current tier.
static func border_color() -> Color:
	return [Color("5a4a3a"), Color("5a4a50"), Color("7a4a90"), Color("b04ab0")][tier()]


static func screen_tint() -> Color:
	return [Color(0, 0, 0, 0), Color(0.25, 0.1, 0.4, 0.04), Color(0.35, 0.1, 0.5, 0.09), Color(0.5, 0.05, 0.5, 0.15)][tier()]


## How fast words appear in a dialogue box (characters a second). Dreaming speech drags.
static func type_speed() -> float:
	return [110.0, 100.0, 80.0, 55.0][tier()]


## The same words with the colour and italic tags taken out, for plain labels.
static func strip(text: String) -> String:
	var re := RegEx.new()
	re.compile("\\[/?(i|b|color)(=#?[0-9a-fA-F]+)?\\]")
	return re.sub(text, "", true)
