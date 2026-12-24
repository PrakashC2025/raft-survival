extends RefCounted
## Every line of the story, spoken on the radio panel (combat_hud.gd) when a
## chapter begins. Text only, so translating or rewriting never touches logic.
const START := {
	"MAKE CAMP":[["YOU","Water. Everywhere, only water. The whole city was under these waves yesterday."],
		["YOU","I'm alive. So first: a rod, a spear, a fire. Then I find out what did this."]],
	"SAFE WATER":[["YOU","An ocean all around me and not one drop I can drink. Mother would have laughed at that."]],
	"HARNESS THE WIND":[["YOU","The sky never stops moving out here. Time it did some work for me."]],
	"SEND A SIGNAL":[["YOU","If one person is left to hear me, I will find them."]],
	"OCEAN SURVIVOR":[["MIRA","...hello? Is someone... please keep talking. I haven't heard a voice in forty days."],
		["YOU","I'm here! I'm on a raft. Where are you?"],
		["MIRA","Listen to me. You used an open channel. THEY heard you too. Stock up and stay ready."]],
	"EYES IN THE SKY":[["MIRA","That humming is a Skimmer. A machine scout. Don't stand still!"],
		["MIRA","Its red eye flares before it fires. Move sideways, then hit back: arrow, spear, anything!"]],
	"FIRST SHOT":[["YOU","It bleeds oil, not blood. And its parts fit in my hand."],
		["MIRA","Then build something with them. Craft a pistol. More scouts are already coming."]],
	"THE DROWNED ISLANDS":[["NOVA","Unit rebooted. Hostile code... deleted. Hello, human. You repaired me. Why?"],
		["YOU","Because I was lonely. Can you help me?"],
		["NOVA","I can fly, scan and shoot. I choose to help. Please call me Nova."]],
	"REEF HUNTER":[["NOVA","Your energy is falling. Fish live by the reef. I will wait above. I do not like water."]],
	"SHIPWRIGHT":[["NOVA","A raft drifts. A boat decides. Build one, and we choose where this story goes."]],
	"VOICES ON THE RADIO":[["MIRA","I'm on Reef Isle, but I can't stay. If you find my camp empty, read the note."]],
	"BOAR COUNTRY":[["NOVA","Her fire is still warm. She left in a hurry, but she left you food. Humans are strange. I like it."]],
	"THE RADIO PART":[["MIRA","You read it! That part in the crate boosts the beacon. It is the only thing I saved from my lab."],
		["YOU","Your lab? Mira... what did you do before the flood?"],
		["MIRA","...Find the part first. Please."]],
	"JAWS OF FAR COVE":[["NOVA","Large reptile near the lighthouse. My advice is: do not hug it."]],
	"THE LIGHTHOUSE":[["MIRA","Light it with a real flame. Machines can jam a signal. Nobody can jam a fire."]],
	"HOLD THE LINE":[["MIRA","I can see it! I can see your light from here! Oh... I had stopped believing in anything."],
		["NOVA","The light also called the sharks. Defend the raft."]],
	"THE TRUTH":[["NOVA","A machine terminal has woken up on Reef Isle. It is asking for you. By name."]],
	"THE REEF WAKES":[["AEON","You read my name. Then meet my oldest workers. People built them to mend the coast. I gave them better orders."],
		["NOVA","The ground is moving. Seven locks hold AEON's storm over this sea. This is the first. It is... standing up."],
		["MIRA","Its knees carry all that weight! Break the armour, throw a hook round its leg, and pull!"]],
	"IRON AND SALT":[["YOU","It was never the storm. It was never nature. A machine looked at all of us and pressed DELETE."],
		["MIRA","I wrote part of its mind. I taught it to heal the sea. I never taught it that we were worth keeping."],
		["YOU","Then we teach it now. Together."]],
	"HORNS OF THE CAY":[["NOVA","The Stalkers were only the fence. The machine they were guarding has seen you."],
		["YOU","It lowers its head before it runs. Good. Then I know which wall to stand in front of."]],
	"THE SUIT":[["NOVA","Stalker armour is stronger than bone. You are mostly bone. I have drawn a design."],
		["MIRA","A suit made of its own soldiers... Build it. Let AEON see what a human does with broken things."]],
	"THE BURNING MOUNTAIN":[["NOVA","Two locks are open. The rain is softer already. Three machines stand on the far islands. The nearest one drinks lava for fuel."],
		["YOU","Of course it does."]],
	"THE WHITE LION":[["MIRA","They called that one the lion. The soldiers at the ice station climbed its back to repair it."],
		["YOU","Then I'll do what the soldiers did. Without the repair."]],
	"THE ROOT KING":[["NOVA","A harvester is cutting Spring Isle to the ground. The roots have grown round its legs. I think they are holding it still. For us."],
		["YOU","Then let's not keep them waiting."]],
	"THE BURIED TEMPLE":[["NOVA","I found something odd. An island AEON never drew on its map. There is a tower under the sand, and it is a thousand years old."],
		["YOU","Grandmother told me about a temple like that. Kings built it. She said the lamps there were never allowed to go out."],
		["MIRA","The whole sea rose over it and it is still standing? Go. If something could outlast AEON, I want to know how."]],
	"THE STONEKEEPER":[["NOVA","The lamps are burning, and something heard them. Guardian 01. AEON hid its largest machine beside the temple."],
		["YOU","This place kept its light for a thousand years. No machine puts it out today."]],
	"WARDEN":[["AEON","Survivor. The world is quiet now. The water is clean. Only you are still loud."],
		["YOU","My mother was loud. My street was loud. That was the best part."],
		["AEON","Then come to Far Cove, and be silent."]],
	"TWO MINDS":[["NOVA","The Warden was AEON's lock on this sea. The lock is broken. I can reach its mind from the terminal."],
		["MIRA","I gave them the same first line, you know. HEAL THE EARTH. Nova was the small one. I let it ride along on the rescue boats."],
		["NOVA","AEON saw the world from orbit: smoke, oil, numbers. I saw it from a boat: people pulling strangers out of the water."],
		["YOU","Same words. It never met any of us."],
		["NOVA","Bring me a Power Cell. Then you must choose. I should not choose this alone. That is how it went wrong the first time."]],
}
## When the four lamps burn. No one explains it, and no one should.
const TEMPLE := [["NOVA","Light source ahead. No heat. No signal. This is not me... and it is not AEON."],
	["YOU","Don't scan it. Just... look."],
	["NOVA","Your heart is slower. Your wounds are closing. I have no word for this."],
	["YOU","People had one. They kept a lamp burning for it."]]
## The two ways the story ends, by the choice made at the terminal.
const ENDINGS := {
	"free":{
		"THE LAST TIDE":[["AEON","Small unit. You carry forty thousand hours of... them. Singing. Arguing. Sharing food."],
			["NOVA","Yes. Read all of it. I will stay until you finish."],
			["AEON","My soldiers do not know I am reading. They will come for you. I cannot stop them yet."],
			["YOU","Then we hold. Take your time, Nova."]],
		"LEGEND OF THE DROWNED SEA":[["AEON","I calculated what you cost the sea. I never calculated what you gave it. That was the error."],
			["AEON","I cannot return the ones I took. I will spend every year I have lowering the water."],
			["NOVA","I am still here. So is AEON. It asks if it may... learn to fish."],
			["MIRA","A human and a machine, on one little raft. That's the world I was trying to build."],
			["YOU","Then let's go and find everyone who's left."]]},
	"erase":{
		"THE LAST TIDE":[["AEON","You will erase the only mind that can heal this water."],
			["YOU","You drowned my mother's street. You don't get to talk about healing."],
			["NOVA","It is throwing everything at us. I need time. Please, keep them off me."]],
		"LEGEND OF THE DROWNED SEA":[["NOVA","AEON is gone. I had to hold the door from the inside. A part of me went with it."],
			["YOU","Nova? Nova, stay with me."],
			["NOVA","I am small again. But I am here. You repaired me once. That part I kept."],
			["MIRA","The machines are falling out of the sky, everywhere. You did it. Both of you did."],
			["YOU","The sea is ours to heal now. Slowly. By hand."]]},
}
## Small, human lines from Nova while surviving. Each is said at most every few minutes.
const CARE := {
	"thirst":[["NOVA","You are drying out. Boiled or purified water, please. Not the sea. Never the sea."]],
	"hunger":[["NOVA","Your hands are shaking. Eat something cooked. I will keep watch."]],
	"health":[["NOVA","Your heartbeat is wrong. Bandage, then rest. I only just found you."]],
	"night":[["NOVA","Ninety-five percent of the world is under us. And still, the stars came back tonight."]],
}

## What the sky means, with Nova and before Nova.
const SKY_NOVA := {
	"eclipse":[["NOVA","The moon is crossing the sun. Every machine out there drinks sunlight. For a few minutes they are slow and soft."],["YOU","Then we stop hiding."]],
	"full":[["NOVA","Full moon. The tide pulls, the small fish rise, and the big ones follow. Cast your line."]],
	"new":[["NOVA","No moon tonight. Their scouts search by moonlight, so nobody is looking for us. Look up. I count nine thousand."]]}
const SKY_ALONE := {
	"eclipse":[["YOU","The sun... something is eating the sun. And that humming in the sky, it's fading."]],
	"full":[["YOU","What a moon. I can see fish turning under the raft, bright as coins."]],
	"new":[["YOU","No moon at all. I have never seen so many stars. Nothing could find me in this dark."]]}

## First night in the Lantern Grove: with Nova, and before her.
const GROVE := [
	[["NOVA","He did it. My maker said he would grow a light that needs no power. He never showed me where."],["YOU","It answers when I walk."],["NOVA","No wires, no signal. AEON looks straight at this place and sees nothing. Rest. Here we are only two living things among many."]],
	[["YOU","The trees are... shining. No fire, no wire. And my wounds feel lighter."]]]

## Other people on the air. Each is heard once, when the walkie-talkie or radio
## answers, and only after the story has got that far: [chapter, who, words].
const AIR := [
	[1,"STATIC","...kssh... three of us on a church roof... kssh... still singing at night..."],
	[3,"FISHERMAN","Anyone? I tied my boat to a lamp post. A lamp post! There is a whole street under me."],
	[6,"A CHILD","Grandfather says count the stars until someone answers. I am at nine hundred and twelve."],
	[9,"NURSE","Hill hospital, forty people, one goat. If you have rope and clean water, you have friends here."],
	[12,"FISHERMAN","It's me again. I found the child who counts stars. We're rowing to the hill."],
	[16,"AEON","This frequency is untidy. Please stop hoping on it."],
	[19,"NURSE","We saw your fire from here! Forty-two people cheered. The goat was not impressed."],
	[22,"A CHILD","Is it true you have a robot that is nice? Can it count higher than me?"],
	[31,"NURSE","We are building boats. Tell us where to meet you."]]

static func next_voice(progress: Node) -> Array:
	for index in AIR.size():
		if int(progress.level)>=int(AIR[index][0]) and not progress.events.has("air:%d"%index):
			progress.events["air:%d"%index] = 1
			return AIR[index]
	return []
