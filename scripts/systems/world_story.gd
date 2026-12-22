class_name WorldStory
extends RefCounted
## What people say in the overworld (Chapter One). Every conversation is a "node":
##   {"who": "Name", "text": "what they say", "choices": [choice, ...]}
## and a choice is {"label": "what you say", "next": another node (or null to end), "do": [actions], "need_gold": n}.
## Actions (run when you pick the choice), each an array:
##   ["flag", name]   ["quest", id]  (start)   ["done", id]  (hand in and reward)   ["align", "mercy"|"memory", +1/-1]
##   ["rep", faction, +1/-1]   ["gold", n]   ["item", rarity]   ["heal"]
## Mercy is + and Necessity is -; Memory is + and Oblivion is -.
##
## TONE: the plain version of every line is what a new player reads. As Home.dream rises (see dream.gd)
## people slip: Dream.pick() chooses between hand-written versions, and Dream.warp() (run on every
## line by the dialogue box) adds drift and whispers. Never put a number about the dream in any line.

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


## Choose a wording by how far the dream has gone: plain, uneasy, strange, dreaming.
static func _t(plain: String, uneasy := "", strange := "", dreaming := "") -> String:
	return Dream.pick(plain, uneasy, strange, dreaming)


## How the village remembers you. Gets worse with every life you have thrown away.
static func blame_line() -> String:
	var lives := Home.deaths
	if lives <= 0 and Home.expeditions <= 0:
		return _t("We buried someone with your face.",
			"We buried someone with your face. Or we are about to.",
			"We buried someone with your face, and it got up and came back wearing you.",
			"we buried your face and your face and your face")
	if lives <= 2:
		return _t("You again. There %s %d grave%s with your face in the yard." % ["is" if lives <= 1 else "are", maxi(1, lives), "" if lives <= 1 else "s"],
			"You again. There %s %d grave%s with your face in the yard, and I never saw them dug." % ["is" if lives <= 1 else "are", maxi(1, lives), "" if lives <= 1 else "s"],
			"You again. %d grave%s in the yard, and each one is warm." % [maxi(1, lives), "" if lives <= 1 else "s"],
			"%d graves. they are all open. they are all yours." % maxi(1, lives))
	return _t("%d graves in the yard now, and every one of them is yours." % lives,
		"%d graves in the yard now. I stopped counting where they end." % lives,
		"%d graves, and you walk in as if the yard were a doorway." % lives,
		"%d graves. %d graves. the yard is a doorway and you keep using it." % [lives, lives])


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
	return _n("", "You wake up next to the well in the village of Embervale. You have a %s's gear on you, and you do not remember putting it on. You do not remember anything before this.\n\nThe villagers are staring at you. They seem to know your face." % cls,
		[_c("Get up.", _n("", "People turn away as you walk by. Find Elder Aldric by the Town Hall. He is the only one still willing to talk to you.\n\nWalk with W A S D or the arrow keys, or click where you want to go. Press E to talk. Foes on the roads will chase you, and touching one starts a fight. Press Esc to save or pause.", [_c("Begin.", null, [["flag", "intro_done"]])]))])


# ---------------------------------------------------------------------------
# Elder Aldric, the Synod of the Ninth Ember (they believe in remembering)
# ---------------------------------------------------------------------------
static func _aldric() -> Dictionary:
	var who := "Elder Aldric"
	if not _f("met_aldric"):
		var what_did := _n(who, "%s\n\nYou have died in the crypt eight times. Each time, something came back up out of it with your face. Whatever it was, it was not you. We held a funeral every time, and every time you turned up to ask whose it was." % blame_line(),
			[_c("Why don't I remember any of it?", _n(who, _t("The god under the crypt is dreaming, and the dream takes memories. Each time you come back, you have lost everything. We call that a dimming. You are on your ninth.\n\nThe Synod keeps a record of every life you have lived. I would like you to read it one day. First, the roads are full of wolves and bandits. Clear them, and show the village you can still fight.",
					"The god under the crypt is dreaming, and the dream takes memories. Each time you come back, you have lost everything. We call that a dimming. You are on your ninth. I have said this before, I think. Somewhere.\n\nThe Synod keeps a record of every life you have lived. First, the roads: clear the wolves and bandits, and show the village you can still fight.",
					"The god under the crypt is dreaming, and you are in the dream, and so am I. We call it a dimming. You are on your ninth. The roads are full of wolves. They were never wolves before.\n\nClear them. Prove you are the one who left."),
				[_c("I'll do it.", null, [["flag", "met_aldric"], ["quest", "face"]]), _c("Why should I trust the Synod?", _n(who, "You shouldn't, not blindly. Trust the record. It has never lied to me, and it has never forgiven me either.", [_c("Fine. What do you need?", null, [["flag", "met_aldric"], ["quest", "face"]])]))])),
			_c("Maybe they deserved it.", _n(who, "Maybe some of them did. You said exactly that last time, too. Show me you are not him. Clear the roads.", [_c("...Fine.", null, [["flag", "met_aldric"], ["quest", "face"], ["align", "mercy", -1]])]))])
		return _n(who, _t("You must have a lot of questions. Before I answer them, I need to know if you are the same person I have been burying.",
				"You must have a lot of questions. Before I answer them, I need to know if you are the same person I have been burying. You have the look of him.",
				"You woke with questions again. Good. They are the same questions. Sit, if the bench is still there."),
			[_c("Who are you?", _n(who, "Aldric. I am the Elder here, and I keep the records of the Synod of the Ninth Ember. We believe the dream can only be healed if we remember everything it takes.", [_c("What did I do?", what_did)])), _c("What did I do?", what_did)])
	# A quest is waiting to be handed in.
	if _q("face") == 2:
		return _n(who, "I watched you from the hall. You fight like someone who has done it a thousand times and remembers none of them. That worries me more than I like to say.\n\nThe village will talk about it, a little.",
			[_c("Tell me about the records.", _n(who, "I write down every life you live, the good and the bad. The Synod believes the only way to heal the dream is to remember all of it. The Ashen Court believes the only mercy is to let it all go. In time you will have to decide which of us is right.\n\nFor now, how do you want me to write you down?",
				[_c("Remember everything. Write it all.", null, [["done", "face"], ["align", "memory", 1], ["rep", "synod", 1], ["flag", "stance_memory"]]),
				 _c("Write less. Some things should be let go.", null, [["done", "face"], ["align", "memory", -1], ["rep", "court", 1], ["flag", "stance_oblivion"]])]))])
	if _q("face") == 3 and _q("stair") == 0:
		if _q("echo") == 3:
			return _n(who, "Rook sent word about the chapel. So the dream has been copying you.\n\nThere is a stair below the village, called the Weeping Stair, and it goes down further than any of your lives has gone. I think whatever wears your face is waiting at the bottom. I want you to go down and see how far you can get.",
				[_c("I'll go down.", null, [["quest", "stair"]]), _c("Not yet.")])
		return _n(who, "The road splits here. West is the Greywood, where the Free Companies make their stand. East is the Ashen Moor, where the Ashen Court and the Gravewardens argue over the dead. North-west is the Drowned Chapel, where the Choir sings. Go wherever you like, and please come back alive.")
	if _q("stair") == 1:
		return _n(who, "The Weeping Stair is north of the village, past the plaza. Take the gate and go as deep as you can. Reach the seventh stage and come tell me what you saw.")
	if _q("stair") == 2:
		return _n(who, "You made it back. Did you see it? A figure in the dark with a stranger's eyes and your hands?\n\nThe dimming is not a curse laid on you. It is something that wants to finish. I only wish I knew who it wants to finish with.",
			[_c("What do we do now?", _n(who, "Rest. Spend what you have earned. The road south is covered in fog, and I think the fog is the dream. The next dimming will be worse than this one.\n\nThat is the end of Chapter One. The road south opens in the next chapter. Until then, the crypt and the roads are yours.", [_c("Understood.", null, [["done", "stair"], ["flag", "chapter1"]])]))])
	if _q("stair") == 3:
		return _n(who, "Chapter One is written. The rest of the road is still dreaming. Go and become someone worth writing about.")
	return _n(who, "Clear the roads first. Then we will talk properly.")


# ---------------------------------------------------------------------------
# Mara, Pip: the village remembers
# ---------------------------------------------------------------------------
static func _mara() -> Dictionary:
	var who := "Mara Voss"
	if _f("mara_forgiven"):
		return _n(who, _t("Sit down if you want to. I can't promise I won't flinch. But sit.",
			"Sit down if you want to. I can't promise I won't flinch. You sit the way he did.",
			"Sit. You always sit there. He sat there too, and he has your hands."))
	var pay := _n(who, "She counts the coins and does not smile. \"The burial fund thanks you. I don't. But thank you.\"", [_c("It's a start.", null, [["flag", "mara_forgiven"], ["align", "mercy", 1]])])
	return _n(who, blame_line() + "\n\nMy husband went down after you the second time. I buried an empty box. Please take your meals somewhere else.",
		[_c("I'm sorry. Take this for the burial fund. (100 gold)", pay, [["gold", -100]], {"need_gold": 100}),
		 _c("I don't remember him.", _n(who, "No. That is the worst part. You never do.", [_c("...")])),
		 _c("Leave.", null)])


static func _pip() -> Dictionary:
	var who := "Pip"
	if _f("pip_met"):
		return _n(who, _t("Are you going down to the crypt again? If you see my brother's scarf, bring it back. It's red.",
			"Are you going down to the crypt again? If you see my brother's scarf, bring it back. It's red. It was red.",
			"My brother's scarf is red. It is also the colour of the inside of the well. Bring it back, please, whichever one you find."))
	var line := _t("You had a red scarf the last time you were here. It was my brother's.",
		"You had a red scarf the last time. It was my brother's. You are not wearing it now. Why aren't you wearing it?",
		"You are wearing my brother's scarf. No. You are not. But you were.")
	if Home.deaths <= 0 and Home.expeditions <= 0:
		line = _t("You look like the man who took my brother's red scarf. Except you are not wearing it.",
			"I dreamed you wearing my brother's red scarf. You are not wearing it. That is somehow worse.",
			"you are wearing my brother's scarf. no. you will be.")
	return _n(who, line, [_c("I'll look for it. (give him 10 gold)", _n(who, "He takes the coins and does not look up. \"Thanks.\"", [_c("Take care.")]), [["gold", -10], ["flag", "pip_met"], ["align", "mercy", 1]], {"need_gold": 10}),
		_c("I'm not him.", _n(who, "That is what he would say too.", [_c("...")]), [["flag", "pip_met"]])])


# ---------------------------------------------------------------------------
# Old Gant, the Free Companies (hired swords)
# ---------------------------------------------------------------------------
static func _gant() -> Dictionary:
	var who := "Old Gant"
	var q := _q("wood")
	if q == 0:
		if _q("face") < 3:
			return _n(who, "Stranger. Show me you can use that steel on the roads near Embervale, then we'll talk about work. The Companies don't hire the untested.")
		return _n(who, "So you're the one everyone talks about. Good. Men who have already died don't mind long odds.\n\nWolves have taken the wood. Worse, Captain Sorn has too. He was one of mine until he stole our payroll and ran, and now he leads the bandits. Thin the wolves, and bring me his head or his apology. I pay the same for either.",
			[_c("I'll handle it.", null, [["quest", "wood"]]), _c("What do I get out of it?", _n(who, "Coin, steel, and the Companies' name behind yours when the Synod comes asking what you are.", [_c("Deal.", null, [["quest", "wood"]])]))])
	if q == 1:
		return _n(who, "Wolves and bandits first, then Sorn. Our camp is here, and the fire is warm. Try not to die out there.")
	if q == 2:
		return _n(who, "Sorn is down, and you are still breathing. That is rare. Did he beg?\n\nI can take his purse and call it settled. Or I can send word that he is pardoned, which is a mercy the Companies rarely show. It is your blade, so it is your call.",
			[_c("Take the ransom. A debt is a debt.", null, [["done", "wood"], ["align", "mercy", -1], ["rep", "companies", 1], ["gold", 60]]),
			 _c("Pardon him. He has been punished enough.", null, [["done", "wood"], ["align", "mercy", 1], ["rep", "companies", 1]])])
	return _n(who, _t("Come back when the wood is quiet again. Ha. It never is.",
		"Come back when the wood is quiet again. It was quiet a moment ago. I didn't like it.",
		"The wood is quiet again. Listen. No, listen. It is breathing in time with you."))


# ---------------------------------------------------------------------------
# Seraphine (the Ashen Court: let the dead go) and Sister Vael (the Gravewardens: keep their names)
# ---------------------------------------------------------------------------
static func _seraphine() -> Dictionary:
	var who := "Seraphine"
	var q := _q("moor")
	if q == 0:
		if _q("face") < 3:
			return _n(who, "Not yet. Come back when the village has stopped hating you so loudly.")
		return _n(who, "So you are the one they all talk about. I speak for the Ashen Court. We believe that remembering the dead is a cruelty, and that they rest only when the living stop saying their names.\n\nThe Gravewardens keep a book with the name of every grave on this moor. If it burns, half of these corpses will lie down for good. The Pyre-Tender guards it, and he is not easy.",
			[_c("I'll fight the dead and take the book.", null, [["quest", "moor"]]), _c("Who is Sister Vael?", _n(who, "The warden with the lantern. She believes the names are the only thing keeping the dead from being meat. She isn't wrong. She isn't right either.", [_c("I'll do it.", null, [["quest", "moor"]])]))])
	if q == 1:
		return _n(who, "Eight of the restless dead first, then the Tender. The book is bound in grave-wax. It smells like regret.")
	if q == 2:
		return _n(who, "You brought the whole thing. Now it goes in the fire, and eight hundred names go with it. Or Vael gets it back, and the moor keeps its dead awake.\n\nChoose. I will not ask twice.",
			[_c("Burn it. Let the dead rest.", null, [["done", "moor"], ["align", "memory", -1], ["rep", "court", 1], ["rep", "wardens", -1], ["flag", "ledger_burned"]]),
			 _c("I'll return it to Vael.", null, [["done", "moor"], ["align", "memory", 1], ["rep", "wardens", 1], ["rep", "court", -1], ["flag", "ledger_returned"]])])
	return _n(who, _t("The dead sleep, or they don't, and either way I can find a use for you. Come back when you want to be useful again.",
		"The dead sleep, or they don't. Lately I can't tell which of us is which.",
		"The dead are sleeping. We are the ones being dreamed. Come back when you want to be useful, or when you want to be remembered."))


static func _vael() -> Dictionary:
	var who := "Sister Vael"
	if _f("ledger_returned"):
		return _n(who, "You brought the names home. The Gravewardens will remember you in every verse of the burying song. Take care of what you have been given.")
	if _f("ledger_burned"):
		return _n(who, _t("Her lantern is dim. \"You burned them. Eight hundred names in one fire. I hope the quiet was worth it.\"",
			"Her lantern is dim. \"You burned them. Eight hundred names. I can still hear every one of them.\"",
			"Her lantern is dim. \"Eight hundred names. They are all here, standing behind you. Do not turn round.\""))
	if _q("moor") >= 1:
		return _n(who, "I know what Seraphine asked you to do, and I cannot stop you. I will only remind you that a name nobody says stops being true.")
	return _n(who, "The dead have names, and the Gravewardens keep them. If anyone asks you to burn the book, remember who has the lantern.")


# ---------------------------------------------------------------------------
# Rook (the Choir: sing the dream to sleep) and the Echo
# ---------------------------------------------------------------------------
static func _rook() -> Dictionary:
	var who := "Rook"
	var q := _q("echo")
	if q == 0:
		var ready: bool = _q("face") == 3 and (_q("wood") == 3 or _q("moor") == 3)
		if not ready:
			return _n(who, "Not yet. The chapel is not for strangers. Find out where you stand first, then come back.")
		return _n(who, "You have ash and iron on you, and the memories of two other people. Good. The Choir has a favour to ask.\n\nIn the Drowned Chapel there is a voice singing, and the voice is yours. Nine times you have stood there, and nine times the dream kept a copy. Go in, put it down, and tell me what it says.",
			[_c("What does the Choir want?", _n(who, "To sing the dream to sleep. The Synod would write it down. The Court would burn it. We would lull it. We do not have to be right, only gentle.", [_c("I'll go.", null, [["quest", "echo"]])])),
			 _c("I'll go.", null, [["quest", "echo"]])])
	if q == 1:
		return _n(who, "The drowned first, then your Echo. The chapel is to the north. Do not listen to the first verse.")
	if q == 2:
		return _n(who, "You are still humming it. Tell me, when it spoke to you, did you answer?",
			[_c("I said its name. I made it mine.", _n(who, "That is a kindness, and a dangerous one. You have taken the Echo into yourself. The Choir will remember it for you.", [_c("What was it?", null, [["done", "echo"], ["align", "mercy", 1], ["align", "memory", 1], ["rep", "choir", 1], ["flag", "echo_claimed"]])])),
			 _c("I silenced it. It was not me.", _n(who, "That is a necessity, and a lonely one. The song will be quieter without it. You may hear it less in the dark.", [_c("What was it?", null, [["done", "echo"], ["align", "mercy", -1], ["rep", "choir", 1], ["flag", "echo_silenced"]])]))])
	return _n(who, _t("The Echo said one thing before it fell: you are not the first to stand there, and you are not the ninth. Aldric will want to hear that.",
		"The Echo said one thing before it fell: you are not the first to stand there, and you are not the ninth. Tell Aldric. Tell him quietly.",
		"The Echo said you are not the ninth. It said you are the first, and the ninth, and the one that stays. Tell Aldric. Tell the well."))


# ---------------------------------------------------------------------------
# Gatekeeper Iven
# ---------------------------------------------------------------------------
static func _iven() -> Dictionary:
	var who := "Gatekeeper Iven"
	return _n(who, _t("The Weeping Stair goes down into the old crypt. Every stage is harder than the last, but every stage pays better.\n\nBring a good weapon, and eat before you go. If you don't come back, I will say a few kind words over a hole that looks like you.",
			"The Weeping Stair goes down into the old crypt. Every stage is harder than the last, and every stage pays better. Mind the walls. They are damp in a way I do not like.\n\nBring a good weapon, and eat before you go. If you don't come back, I will say a few kind words over a hole that looks like you.",
			"The Weeping Stair goes down. It also goes up, some mornings. Every stage is harder than the last, and the walls keep your footprints.\n\nBring a good weapon. If you don't come back, I will say kind words over a hole shaped like you. I have said them already."),
		[_c("I'm ready to descend.", null, [["gate"]]), _c("Not yet.")])
