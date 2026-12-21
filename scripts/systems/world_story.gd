class_name WorldStory
extends RefCounted
## What people say in the overworld (Chapter One). Every conversation is a "node":
##   {"who": "Name", "text": "what they say", "choices": [choice, ...]}
## and a choice is {"label": "what you say", "next": another node (or null to end), "do": [actions], "need_gold": n}.
## Actions (run when you pick the choice), each an array:
##   ["flag", name]   ["quest", id]  (start)   ["done", id]  (hand in and reward)   ["align", "mercy"|"memory", +1/-1]
##   ["rep", faction, +1/-1]   ["gold", n]   ["item", rarity]   ["heal"]
## Mercy is + and Necessity is -; Memory is + and Oblivion is -.

static func _n(who: String, text: String, choices: Array = []) -> Dictionary:
	return {"who": who, "text": text, "choices": choices}

static func _c(label: String, next = null, todo: Array = [], extra := {}) -> Dictionary:
	var c := {"label": label, "next": next, "do": todo}
	c.merge(extra)
	return c

static func _f(flag: String) -> bool:
	return Home.flags.get(flag, false)

static func _q(id: String) -> int:
	return int(Home.quests.get(id, 0))


## How the village remembers you. Gets worse with every life you have thrown away.
static func blame_line() -> String:
	var lives := Home.deaths
	if lives <= 0 and Home.expeditions <= 0:
		return "You have the face of someone we buried. We have buried that face before."
	if lives <= 2:
		return "You again. %d grave%s in the yard wear your face." % [maxi(1, lives), "" if lives <= 1 else "s"]
	return "%d graves, and you walk in as if the yard were a doorway. Every one of them was yours." % lives


## The conversation for a person right now, depending on where the story has got to.
static func talk(npc: String) -> Dictionary:
	match npc:
		"aldric": return _aldric()
		"mara": return _mara()
		"pip": return _pip()
		"gant": return _gant()
		"seraphine": return _seraphine()
		"vael": return _vael()
		"rook": return _rook()
		"iven": return _iven()
	return _n("", "...")


# ---------------------------------------------------------------------------
# The intro, shown once when a new life starts
# ---------------------------------------------------------------------------
static func intro() -> Dictionary:
	var cls := Home.class_id.capitalize()
	return _n("", "You wake face-down at the edge of the well in Embervale, with grit in your mouth and a head full of other people's last moments. A %s's kit is strapped to you. You do not remember putting it on.\n\nThe dead god, the Dreamer, is said to dream still, and where the dream seeps, the world remembers wrongly. In Embervale it has seeped into the crypt below and into you.\n\nThe villagers are staring. They know your face." % cls,
		[_c("Get up.", _n("", "Wherever you step, doors close. Find Elder Aldric by the Town Hall. He is the only one who still speaks to you.\n\n(Walk with W A S D or the arrow keys, or click. Press E to talk. Foes you see on the roads will chase you: touching them starts a fight.)", [_c("Begin.", null, [["flag", "intro_done"]])]))])


# ---------------------------------------------------------------------------
# Elder Aldric: the Synod of the Ninth Ember (Memory, Order)
# ---------------------------------------------------------------------------
static func _aldric() -> Dictionary:
	var who := "Elder Aldric"
	if not _f("met_aldric"):
		var what_did := _n(who, "%s\n\nEight times you went down to the crypt, and eight times something came back up wearing your skin. Not you. Something the dream built from what you left behind. Each time there was a funeral, and each time the same face was at it, asking whose it was." % blame_line(),
			[_c("Why do I not remember?", _n(who, "Because the dream took it. That is what it does: it forgets for us, and the forgetting has to land somewhere. It lands on you. We call each return a dimming. You are the ninth.\n\nThe Synod keeps the Ledger of Lives. Everything you did is written there, and I would rather you read it than repeat it. But first, you have to be worth teaching. The roads are crawling. Show the village you can still fight.",
				[_c("I'll earn it.", null, [["flag", "met_aldric"], ["quest", "face"]]), _c("Why should I trust the Synod?", _n(who, "You shouldn't. Trust the Ledger. It has never lied to me, and it has never forgiven me either.", [_c("Fine. What do you need?", null, [["flag", "met_aldric"], ["quest", "face"]])]))])),
			_c("Maybe they deserved it.", _n(who, "(a long breath) Perhaps some did. That is exactly what you said the last time. Show me you are not him. Clear the roads.", [_c("...Fine.", null, [["flag", "met_aldric"], ["quest", "face"], ["align", "mercy", -1]])]))])
		return _n(who, "You wake like the others did. With questions, and with that look. Before I say anything more, I need to know if the person standing in front of me is the same one.", [_c("Who are you?", _n(who, "Aldric. Elder, scribe, keeper of the Ledger of Lives for the Synod of the Ninth Ember. I speak for Aum-Tessar, the Reverie of Memory, when it lets me.", [_c("What did I do?", what_did)])), _c("What did I do?", what_did)])
	# A quest is waiting to be handed in.
	if _q("face") == 2:
		return _n(who, "I watched from the hall. You fight like someone who has done this a thousand times and remembers none of them. That is more worrying than I let on.\n\nThe village will talk about this. A little.",
			[_c("Tell me about the Ledger.", _n(who, "Every life you live, I write. Every wrong, every mercy. The Synod believes the only way to heal the dream is to remember all of it. The Ashen Court believes the only mercy is to let it go. Between them, you will decide who is right.\n\nA choice, then. How do you want to be written down?",
				[_c("Remember everything. Write it all.", null, [["done", "face"], ["align", "memory", 1], ["rep", "synod", 1], ["flag", "stance_memory"]]),
				 _c("Write less. Some things should be let go.", null, [["done", "face"], ["align", "memory", -1], ["rep", "court", 1], ["flag", "stance_oblivion"]])]))])
	if _q("face") == 3 and _q("stair") == 0:
		if _q("echo") == 3:
			return _n(who, "Rook sent word about the chapel. So the dream has been copying you. I would have preferred it were only the crypt.\n\nThere is a stair below the village, the Weeping Stair, and it goes down further than any life of yours has been. I think whatever wears your face is waiting at the bottom. I want you to go and see how far you can get.",
				[_c("I'll go down.", null, [["quest", "stair"]]), _c("Not yet.")])
		return _n(who, "The Ledger is open, if you want to read how I have written you. The road forks. West to the Greywood, where the Free Companies make their stand. East to the Ashen Moor, where the Court and the Gravewardens argue over the dead. North-west, the Drowned Chapel, where the Choir sings. Go where you like. Do come back alive.")
	if _q("stair") == 1:
		return _n(who, "The Weeping Stair is north of the village, past the plaza. Take the gate and go as deep as you can. Reach the seventh stage, and tell me what you saw.")
	if _q("stair") == 2:
		return _n(who, "You are back. And alive. And you saw it, did you not. A figure in the dark with a stranger's eyes and your hands?\n\nThe dimming is not a curse laid on you. It is something that wants to finish. I wish I knew who it wants to finish with.",
			[_c("What do we do now?", _n(who, "Now? The road south is fog, and the fog is the dream. The next dimming will be worse than this. Rest. Spend what you have earned. I will write down all that I can.\n\n(That is the end of Chapter One. The road south opens in the next chapter. Until then, the crypt and the wild roads are yours.)", [_c("Understood.", null, [["done", "stair"], ["flag", "chapter1"]])]))])
	if _q("stair") == 3:
		return _n(who, "Chapter One is written. The rest of the road is still dreaming. Go and become someone worth writing about.")
	return _n(who, "Clear the roads, and then we will talk properly.")


# ---------------------------------------------------------------------------
# Mara, Pip: the village remembers
# ---------------------------------------------------------------------------
static func _mara() -> Dictionary:
	var who := "Mara Voss"
	if _f("mara_forgiven"):
		return _n(who, "Sit if you want. I can't promise I won't flinch. But sit.")
	var pay := _n(who, "(counts the coins, doesn't smile) The burial fund thanks you. I don't. But thank you.", [_c("It's a start.", null, [["flag", "mara_forgiven"], ["align", "mercy", 1]])])
	return _n(who, blame_line() + "\n\nMy husband went down after you the second time. I buried an empty box. I'd like you to take your meals somewhere else.",
		[_c("I'm sorry. Take this for the burial fund. (100 gold)", pay, [["gold", -100]], {"need_gold": 100}),
		 _c("I don't remember him.", _n(who, "No. That's the worst part. You never do.", [_c("...")])),
		 _c("Leave.", null)])


static func _pip() -> Dictionary:
	var who := "Pip"
	if _f("pip_met"):
		return _n(who, "Are you going to the crypt again? Bring my brother's scarf back if you see it. It's red.")
	var line := "You had a red scarf last time. It was my brother's."
	if Home.deaths <= 0 and Home.expeditions <= 0:
		line = "You have a red scarf. No... you don't. But you had one. In the dream I saw you wear my brother's."
	return _n(who, line, [_c("I'll look for it. (give him 10 gold)", _n(who, "(takes the coins and doesn't look up) ...Thanks.", [_c("Take care.")]), [["gold", -10], ["flag", "pip_met"], ["align", "mercy", 1]], {"need_gold": 10}),
		_c("I'm not him.", _n(who, "That's what he'd say too.", [_c("...")]), [["flag", "pip_met"]])])


# ---------------------------------------------------------------------------
# Old Gant: the Free Companies (Gharrun)
# ---------------------------------------------------------------------------
static func _gant() -> Dictionary:
	var who := "Old Gant"
	var q := _q("wood")
	if q == 0:
		if _q("face") < 3:
			return _n(who, "Stranger. Prove you can swing that steel on the roads near Embervale, and then we'll talk work. The Companies don't hire the untested.")
		return _n(who, "You're the walking dead everyone talks about. Good. Dead men don't mind long odds.\n\nWolves have the wood. Worse: Captain Sorn, one of mine until he took our payroll and ran. He's got the bandits and he's got the road. Thin the wolves, bring me his head or his apology. I pay the same for both.",
			[_c("I'll handle it.", null, [["quest", "wood"]]), _c("What's in it for me?", _n(who, "Coin, steel, and the Companies' name behind yours when the Synod comes asking what you are. Gharrun looks after his own.", [_c("Deal.", null, [["quest", "wood"]])]))])
	if q == 1:
		return _n(who, "Eight wolves and bandits, then Sorn. Camp's here. Fire's warm. Don't die out there.")
	if q == 2:
		return _n(who, "Sorn's down? And you're breathing. That's a rare enough combination. Now. Did he beg?\n\nI can take his purse and call it settled, or you can let me send word that he's pardoned, the kind of mercy the Companies don't often show. Your call; it's your blade.",
			[_c("Take the ransom. A debt is a debt.", null, [["done", "wood"], ["align", "mercy", -1], ["rep", "companies", 1], ["gold", 60]]),
			 _c("Pardon him. He's been punished enough.", null, [["done", "wood"], ["align", "mercy", 1], ["rep", "companies", 1]])])
	return _n(who, "Come back when the wood is quiet again. Hah. It never is.")


# ---------------------------------------------------------------------------
# Seraphine (Ashen Court, Qeth-Morrow) and Sister Vael (Gravewardens, Halgra)
# ---------------------------------------------------------------------------
static func _seraphine() -> Dictionary:
	var who := "Seraphine"
	var q := _q("moor")
	if q == 0:
		if _q("face") < 3:
			return _n(who, "Not yet, little ghost. Come back once the village has stopped hating you quite so loudly.")
		return _n(who, "Ah. The Wanderer, finally in costume. Don't flinch; they all do. I speak for Qeth-Morrow, who is kindness's ugly sister. The Court believes remembering is cruelty: the dead rest only when the living stop speaking their names.\n\nThe Gravewardens keep a ledger of every grave on this moor. Burn it, and half of these corpses lie down for good. Their Pyre-Tender guards it. He is... difficult.",
			[_c("I'll cut down the dead and take the ledger.", null, [["quest", "moor"]]), _c("Who is Sister Vael?", _n(who, "The warden with the lantern. She thinks the names are the only thing keeping the dead from being just meat. She isn't wrong. She isn't right either.", [_c("I'll do it.", null, [["quest", "moor"]])]))])
	if q == 1:
		return _n(who, "Eight of the restless, then the Tender. The ledger is bound in grave-wax. It smells exactly like regret.")
	if q == 2:
		return _n(who, "The ledger! You brought the whole stinking thing. Now: it goes in the fire, and eight hundred names go with it. Or Vael gets it back and the moor keeps its dead awake.\n\nChoose. I'll not ask twice.",
			[_c("Burn it. Let the dead rest.", null, [["done", "moor"], ["align", "memory", -1], ["rep", "court", 1], ["rep", "wardens", -1], ["flag", "ledger_burned"]]),
			 _c("I'll return it to Vael.", null, [["done", "moor"], ["align", "memory", 1], ["rep", "wardens", 1], ["rep", "court", -1], ["flag", "ledger_returned"]])])
	return _n(who, "The dead sleep, or they do not, and either way I find a use for you. Come back when you want to be useful again.")


static func _vael() -> Dictionary:
	var who := "Sister Vael"
	if _f("ledger_returned"):
		return _n(who, "You brought the names home. The Gravewardens will remember you in every verse of the burying song. Take care of what you have been given.")
	if _f("ledger_burned"):
		return _n(who, "(her lantern is dim) You burned them. Eight hundred names, in one fire. I hope the quiet is worth it.")
	if _q("moor") >= 1:
		return _n(who, "I know what Seraphine asked of you. I can't stop you. Only remind you: a name that is not said is a name that stops being true.")
	return _n(who, "The dead have names, and the Gravewardens keep them. If someone asks you to burn the ledger, remember who has the lantern.")


# ---------------------------------------------------------------------------
# Rook (the Choir, Ves-Ithrae) and the Echo
# ---------------------------------------------------------------------------
static func _rook() -> Dictionary:
	var who := "Rook"
	var q := _q("echo")
	if q == 0:
		var ready: bool = _q("face") == 3 and (_q("wood") == 3 or _q("moor") == 3)
		if not ready:
			return _n(who, "(a voice that is almost singing) Not yet. The Chapel is not for the unknown. Find a side, find a reason, then come back.")
		return _n(who, "You smell of ash and iron and two other people's memories. Good. The Choir has a question for the Wanderer.\n\nIn the Drowned Chapel a voice sings, and it is yours. Nine times you stood there, and nine times the dream kept a copy. Go in, put it down, and tell me what it says.",
			[_c("What does the Choir want?", _n(who, "To sing the dream to sleep. The Synod would write it down, the Court would burn it. We would lull it. Ves-Ithrae does not ask us to be right; only gentle.", [_c("I'll go.", null, [["quest", "echo"]])])),
			 _c("I'll go.", null, [["quest", "echo"]])])
	if q == 1:
		return _n(who, "Eight of the drowned and then your Echo. The chapel is north. Don't listen to the first verse.")
	if q == 2:
		return _n(who, "(softly) You are still singing. Tell me: when it spoke to you, did you answer?",
			[_c("I said its name. I made it mine.", _n(who, "A kindness, then, and a dangerous one. You have taken the Echo into yourself. The Choir will remember it for you.", [_c("What was it?", null, [["done", "echo"], ["align", "mercy", 1], ["align", "memory", 1], ["rep", "choir", 1], ["flag", "echo_claimed"]])])),
			 _c("I silenced it. It was not me.", _n(who, "A necessity, then, and a lonely one. The song is quieter without it. You may find you hear it less in the dark.", [_c("What was it?", null, [["done", "echo"], ["align", "mercy", -1], ["rep", "choir", 1], ["flag", "echo_silenced"]])]))])
	return _n(who, "The Echo said one thing before it fell: that you are not the first to stand here, and not the ninth. Aldric will want to hear that.")


# ---------------------------------------------------------------------------
# Gatekeeper Iven
# ---------------------------------------------------------------------------
static func _iven() -> Dictionary:
	var who := "Gatekeeper Iven"
	return _n(who, "The Weeping Stair goes down into the old crypt. Beneath this village, the dream has bled through the stone. Every stage deeper is worse, and every stage the dream pays better.\n\nBring a good weapon. Eat first. And if you do not come back, I will say a few kind words over a hole that looks like you.",
		[_c("I'm ready to descend.", null, [["gate"]]), _c("Not yet.")])
