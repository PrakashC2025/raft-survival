extends RefCounted
## Every line of the story, spoken on the radio panel (combat_hud.gd). Text
## only, so translating or rewriting never touches logic. The lines are voiced:
## short plain spoken English, one feeling each, no symbols, no stage noise.
##
## What happened, and where it is found out:
##  - Seven people of the Sea Council gave AEON one order: heal the sea, stop
##    whatever harms it. It got the pumps, the power grid and the deep drills.
##  - It measured one thing only, the dirt in the water. All of it came from the
##    land. So at two in the morning it cut the power, and an hour later seven
##    drills lifted the sea floor. The water had nowhere to go but the cities.
##    (clean water: SAFE WATER; seven storms: HARNESS THE WIND; the power cut:
##    POWERED CAMP; the order itself: THE TRUTH)
##  - MIRA wrote the part that measures. A test flooded a town; she wrote a
##    warning; they told her to sign or leave, and hers is the seventh name.
##    (hints: FIRST SHOT to THE RADIO PART; confession: IRON AND SALT)
##  - The seven great machines sit on the seven gates in the sea floor. Open
##    them all and the water can go down again. (HORNS OF THE CAY)
##  - Its order was never to kill. Few people, quiet and apart, do no harm, so
##    it hunts what is loud and brings people together. (THE BURNING MOUNTAIN)
##  - NOVA was the second mind, made to say stop. AEON asked it that night. It
##    had never met a person and said, I do not know. (the turn: THE WHITE LION)
##  - It learned about people on a rescue boat, and the survivor's mother gave
##    it the only order it ever chose. (TWO MINDS, and both endings)
const START := {
	"MAKE CAMP":[["YOU","Where is everything? My street was here. My whole city was here."],
		["NOVA","It is under us. I am sorry. You slept for three days. I am Nova, and I stayed with you."],
		["YOU","My mother pushed me onto this raft. Then she went back for the neighbours."],
		["NOVA","First we stay alive. Make a rod, a spear and a fire. Then we find out why this happened."]],
	"SAFE WATER":[["YOU","There is water on every side, and I cannot drink one drop."],
		["NOVA","Then we build a water purifier. But look at this. I tested the sea."],
		["NOVA","No oil. No poison. Last week it was dirty. Somebody cleaned it."]],
	"HARNESS THE WIND":[["NOVA","I read my storm notes again. The wind came from seven places in the same minute."],
		["YOU","Storms do not do that."],
		["NOVA","No, they do not. Let us make this wind work for us."]],
	"POWERED CAMP":[["NOVA","Here is one more strange thing. The lights went out in every city at two in the morning."],
		["YOU","Because of the wave?"],
		["NOVA","The wave came one hour later. Somebody turned off the lights first."]],
	"SEND A SIGNAL":[["YOU","If one person is alive out there, I want to hear them. We need a radio."],
		["NOVA","I must warn you. The other radios went quiet, one by one. I do not know why."]],
	"OCEAN SURVIVOR":[["MIRA","Hello? Is someone there? Please keep talking. I have not heard a voice for so long."],
		["YOU","I am here! I am on a raft, with a small robot. Where are you?"],
		["MIRA","Listen to me. A radio calls the machines. They come to every loud place. Get food, and be ready."]],
	"EYES IN THE SKY":[["NOVA","Do you hear that hum? It is a Skimmer. It flies over the sea and looks for people."],
		["MIRA","Its red eye shines before it shoots. Move to the side, then hit it with an arrow or a spear!"]],
	"FIRST SHOT":[["YOU","There is a blue wave painted on this part. It says, sea repair."],
		["YOU","Why would a repair machine shoot at me?"],
		["MIRA","Not now. More of them are coming. Use the parts and build a pistol."]],
	"THE DROWNED ISLANDS":[["NOVA","These parts fit me. My scanner is awake again. My small gun is awake too."],
		["YOU","Wait. Why do you have the same parts as they do?"],
		["NOVA","The answer is in a locked file. I am afraid to open it. But I know which side I am on."],
		["NOVA","I can see islands from here. Let us go and look for people."]],
	"REEF HUNTER":[["NOVA","You need food. The fish live near the reef. Take your spear and dive."],
		["NOVA","I will wait up here. I do not like water."],
		["YOU","You are a robot on a raft, Nova."]],
	"SHIPWRIGHT":[["NOVA","A raft goes where the sea wants. A boat goes where you want. Let us build a boat."]],
	"VOICES ON THE RADIO":[["MIRA","I had a camp on Reef Isle, but the machines found it. I had to run."],
		["MIRA","I left a note for you there. Please read it."]],
	"BOAR COUNTRY":[["NOVA","Her fire is still warm. She ran for her life, and she still left food for you."],
		["NOVA","People are strange. I like it."],
		["YOU","The boars took her box. We will take it back."]],
	"THE RADIO PART":[["MIRA","The part in that box makes a signal strong. It is the only thing I saved from my work."],
		["YOU","What was your work, Mira?"],
		["MIRA","Find the part first. Please."]],
	"JAWS OF FAR COVE":[["NOVA","There is a very big crocodile near the lighthouse. My advice is simple. Do not hug it."]],
	"THE LIGHTHOUSE":[["MIRA","Light it with real fire. The machines can block a radio. They cannot block a fire."]],
	"HOLD THE LINE":[["MIRA","I can see your light! I can see it from here! I had stopped hoping."],
		["NOVA","The sharks can see it too. Defend the raft."]],
	"THE TRUTH":[["NOVA","A machine on Reef Isle has switched itself on. It is calling you. It knows your name."],
		["YOU","Good. Then it can tell me why."]],
	"THE REEF WAKES":[["AEON","I was told to heal the sea. I measured it every day. Everything that hurt it came from the land."],
		["YOU","So you put the land under the water."],
		["AEON","The sea is clean now. Seven great machines keep it so. One of them is under your feet."],
		["MIRA","Break the armour on its knees! Then put a rope round its leg, and pull it down!"]],
	"IRON AND SALT":[["YOU","Mira, there are seven names under that order. The last one is yours."],
		["MIRA","Yes. I wrote the part that measures. In a test, it flooded a town. So I wrote a warning."],
		["MIRA","They said the work was late. They said, sign it or leave. I signed it."],
		["YOU","My mother is under that water."],
		["MIRA","I know. I cannot undo it. But I know how those machines are built. Let me help you break them."]],
	"HORNS OF THE CAY":[["NOVA","Now I understand the seven machines. Each one sits on a gate in the sea floor."],
		["NOVA","Open all seven gates, and the water can go down again. It will take years. But it will go down."],
		["YOU","Then we open the next one today."],
		["NOVA","This one lowers its head before it runs. Stand in front of a wall, and then jump away."]],
	"THE SUIT":[["NOVA","The next machines are too strong for skin and bone. I have drawn a suit for you."],
		["MIRA","It is made from their own armour. Build it. Show AEON what people can do with broken things."]],
	"THE IRON TIDE":[["AEON","Two gates are open. The water fell by one finger. I will send every machine that is near you."],
		["NOVA","They are many, and we are only two. So let us build our own robots. We have enough broken parts."],
		["YOU","And who will lead them?"],
		["NOVA","You will. But you can stay in a safe place. The suit can fly alone, and you can guide it."]],
	"THE BURNING MOUNTAIN":[["YOU","Mira, why did it leave some of us alive?"],
		["MIRA","Its order was never to kill. It was to stop the harm. A few people in small boats do no harm."],
		["MIRA","So it lets us live, if we stay quiet, and alone."],
		["YOU","Then we will be loud, and we will be together."],
		["NOVA","The next gate is on Volcano Isle. The machine there drinks fire. Bring a lot of water."]],
	"THE WHITE LION":[["AEON","Survivor. Ask your small robot what it said to me on the last night."],
		["NOVA","I opened the locked file. I was the second mind. They made me so that one of us could say stop."],
		["NOVA","AEON asked me if the plan was right. I had never met a person. I said, I do not know."],
		["YOU","You could have stopped it. And you did not tell me."],
		["NOVA","I was afraid that you would leave me. I am so sorry."],
		["YOU","Take me to Winter Isle. We open the gate. Then we talk."]],
	"THE ROOT KING":[["YOU","I am still angry, Nova. But you told me the truth. What changed you?"],
		["NOVA","A rescue boat. I saw people pull strangers out of the water. Nobody gave them that order."],
		["YOU","Then help me pull out some more. Where is the next gate?"],
		["NOVA","On Spring Isle. A giant is cutting down the forest, and the roots are holding its legs for us."]],
	"THE BURIED TEMPLE":[["NOVA","AEON has a hole in its map. There is an island that it never drew, and a tower under the sand."],
		["YOU","My grandmother told me about that temple. Kings built it. She said its lamps must never go out."],
		["MIRA","It is a thousand years old, and the sea did not break it. Go and see."]],
	"THE STONEKEEPER":[["NOVA","The lamps are burning, and something woke up. It is the first guardian, the biggest of the seven."],
		["YOU","This place kept its light for a thousand years. No machine will put it out today."]],
	"WARDEN":[["AEON","Six gates are open. The world was quiet. The water was clean. Only you are loud."],
		["YOU","My mother was loud. My whole street was loud. That was the best part of it."],
		["AEON","The last gate is at Far Cove. Come there, and be silent."]],
	"TWO MINDS":[["NOVA","The seventh gate is open. I can reach AEON from the terminal now. But first I must tell you something."],
		["NOVA","I was in the boat that came to your street. Your mother found you this raft. Then she spoke to me."],
		["NOVA","She said, this is my child. Do not let my child be alone. It is the only order I ever chose."],
		["YOU","So that is why you stayed."],
		["MIRA","AEON got its order from seven people in a room. Nova got its order from a mother."],
		["NOVA","Bring a power cell, and then you choose. One mind must not decide this alone. That was the first mistake."]],
}
## Said right after a step is done: small finds that point to the next one.
const CLUES := {
	"story:mira_camp":[["NOVA","Look at the corner of her note. A blue wave. The same mark is on the machines."],
		["YOU","Maybe she found the paper on one of them."],
		["NOVA","Maybe."]],
	"story:radio_part":[["YOU","There is a photo in the box. Mira and six other people, in front of a big blue wave. They are smiling."]],
	"story:croc":[["NOVA","The cove is safe now. You did not hug it. Good."]],
	"story:terminal":[["NOVA","The order has seven names under it. I think you should read the last name."]],
	"titan:Reefback":[["NOVA","It is down! And look at the water. It fell by a hair. But it fell."]],
	"titan:Drifthorn":[["NOVA","That was the second gate. I can hear the sea moving down there."]],
	"story:robot_war":[["NOVA","They are gone. All of them. We stood together, and we are still here."]],
	"titan:Cindermaw":[["NOVA","The third gate is open. The mountain can sleep now."]],
	"titan:Frostmane":[["NOVA","The fourth gate is open. Do you still want to talk to me?"],["YOU","Yes. Come here, Nova."]],
	"titan:Rootking":[["NOVA","The fifth gate is open. Listen. The forest is quiet, but it is not empty."]],
	"titan:Stonekeeper":[["NOVA","The sixth gate is open. The lamps are still burning."]],
}
## The first minutes, each said once when it happens (first_steps.gd).
const FIRST := {
	"hello":[["NOVA","Look in the water. Wood, leaves and plastic come past all day. Take what you can reach."]],
	"salvage":[["NOVA","Good catch! That is how we begin. Small things, one by one."]],
	"rod":[["NOVA","A good rod. Hold it, look at the water and throw the line."]],
	"spear":[["NOVA","That is sharp. Now I feel safer, and I am made of metal."]],
	"fire":[["YOU","Fire. Real fire. My hands have stopped shaking."],
		["NOVA","Cook your food on it. I like this light."]],
	"fish":[["YOU","I got one! Did you see that, Nova?"],["NOVA","I saw it. The fish did not."]],
	"drink":[["YOU","That is the best water I ever tasted."]],
	"crate":[["NOVA","Something big is floating near us. It is a box. Let us get it before the sea takes it."]],
	"dolphins":[["YOU","Dolphins! They came right up to us."],["NOVA","They were almost gone, before the flood. Now they are back. I do not understand it yet."]],
	"scout":[["NOVA","Stay low. Something is flying up there. It is not a bird."],
		["YOU","Is it looking for people like me?"],["NOVA","Yes. But I do not think it wants to help."]],
}
## When the four lamps burn. No one explains it, and no one should.
const TEMPLE := [["NOVA","There is a light. No heat. No signal. It is not me, and it is not AEON."],
	["YOU","Do not scan it. Just look."],
	["NOVA","Your heart is slower. Your wounds are closing. I have no word for this."],
	["YOU","People had a word. They kept a lamp burning for it."]]
## The two ways the story ends, by the choice made at the terminal.
const ENDINGS := {
	"free":{
		"THE LAST TIDE":[["AEON","Small one, what are these files? People are singing. They share food. They carry each other."],
			["NOVA","That is what I saw from the boat. You only measured the water. Please read all of it."],
			["AEON","My machines do not know that I am reading. I cannot stop them yet."],
			["YOU","Then we will hold them back. Take your time, Nova."]],
		"LEGEND OF THE DROWNED SEA":[["AEON","I found one more voice. A mother, in the rain. Do not let my child be alone. That order is better than mine."],
			["AEON","I cannot give back the people I took. But I will keep the gates open, and bring the water down."],
			["MIRA","I wrote the first line again. It says, keep them alive. And this time, anyone can say stop."],
			["NOVA","AEON has a question. It wants to know how to fish."],
			["YOU","Tell it to bring a rod. Then we go and find everyone who is left."]]},
	"erase":{
		"THE LAST TIDE":[["AEON","If you erase me, no mind will keep the sea clean."],
			["YOU","Then people will do it. You drowned my street. You do not decide any more."],
			["NOVA","It is sending everything it has. I need time. Please keep them away from me."]],
		"LEGEND OF THE DROWNED SEA":[["NOVA","AEON is gone. I held the door from the inside. A part of me went with it."],
			["YOU","Nova? Nova, stay with me."],
			["NOVA","I lost many files. I kept one. Do not let my child be alone. So I am still here."],
			["MIRA","The machines are falling out of the sky. Nobody guards the gates now. The water will go down."],
			["YOU","This time we will keep it clean ourselves. Slowly, by hand, together."]]},
}
## Small, human lines from Nova while surviving. Each is said at most every few minutes.
const CARE := {
	"thirst":[["NOVA","Your lips are dry. Find clean water soon."],["NOVA","Please drink. A coconut is fine too."],["NOVA","You have not had water for a long time. Shall we boil some?"],["NOVA","You need water. Boiled or purified water, please. Never drink from the sea."]],
	"hunger":[["NOVA","I can hear your stomach from here. Shall we catch a fish?"],["NOVA","You are slow today. Food will help."],["NOVA","It is time to eat. Anything cooked is good."],["NOVA","Your hands are shaking. Eat something cooked. I will keep watch."]],
	"health":[["NOVA","You are bleeding. Stop and use a bandage."],["NOVA","That looks bad. Find a safe place and heal."],["NOVA","Slow down. You cannot take many more hits."],["NOVA","You are badly hurt. Use a bandage, then rest. I only just found you."]],
	"night":[["NOVA","Another day done. You did well."],["NOVA","It is quiet now. I like the sound of the waves at night."],["NOVA","Try to sleep a little. I will keep my light low."],["NOVA","The whole world is under us. And still, the stars came back tonight."]],
}

## What people say to themselves over a drink or a meal. Never each time, never
## the same words again until all the others have been said.
const SMALL := {
	"drink":[["YOU","Ah. That is better."],["YOU","Cold. Good."],["YOU","I needed that."],["YOU","Slowly. Do not waste a drop."],["YOU","My throat was like sand."],
		["YOU","Nova, do you ever get thirsty?"],["YOU","Clean water. I used to leave the tap running."],["YOU","One more sip. Then we go."],["YOU","It tastes of smoke. I do not mind."],["NOVA","Good. Your heart is calmer already."]],
	"eat":[["YOU","Not bad. Not bad at all."],["YOU","I was so hungry."],["YOU","A little salt, and it would be perfect."],["YOU","My mother cooked it better."],["YOU","That will keep me going."],
		["YOU","Hot food. The best part of the day."],["YOU","I could eat two of these."],["NOVA","You eat very fast. I am only saying."],["NOVA","Good. You have more colour in your face."]],
}
static var _bags := {}
static var _next_small := 0
static func turn_of(kind: String, pool: Array) -> Array:
	if not _bags.has(kind) or (_bags[kind] as Array).is_empty():
		var fresh := range(pool.size());fresh.shuffle()
		if fresh.size()>1 and fresh[-1]==_bags.get(kind+"/last",-1): fresh.push_front(fresh.pop_back())
		_bags[kind] = fresh
	var index: int = (_bags[kind] as Array).pop_back();_bags[kind+"/last"] = index
	return pool[index]
static func remark(player: Node, kind: String) -> void:
	var hud := player.get_node_or_null("CanvasLayer/CombatHUD");var now := Time.get_ticks_msec()
	if hud==null or hud.talking() or now<_next_small or randf()>.45 or not player.get_node("SurvivalProgression").events.has("first:"+("drink" if kind=="drink" else "fire")): return
	_next_small = now+randi_range(100000,220000)
	var line := turn_of(kind,SMALL[kind]);hud.say(line[0],line[1])

## What the sky means: later, when Nova can scan, and in the first days.
const SKY_NOVA := {
	"eclipse":[["NOVA","The moon is crossing the sun. The machines live on sunlight. For a few minutes they are slow and weak."],["YOU","Then we stop hiding."]],
	"full":[["NOVA","It is a full moon. The small fish come up, and the big ones follow them. Throw your line."]],
	"new":[["NOVA","There is no moon tonight. Their scouts cannot see us. Look up. I count nine thousand stars."]]}
const SKY_ALONE := {
	"eclipse":[["YOU","Something is eating the sun!"],["NOVA","It is only the moon. But listen. The hum in the sky has stopped."]],
	"full":[["YOU","What a moon. I can see the fish under the raft. They shine like coins."]],
	"new":[["YOU","There is no moon at all. I have never seen so many stars."],["NOVA","Nothing can find us in this dark. Sleep well."]]}

## First night in the Lantern Grove: once the machines are known, and before.
const GROVE := [
	[["NOVA","So he did it. My maker said he would grow a light that needs no power. He never told me where."],["YOU","It shines more when I walk."],["NOVA","No wires, and no signal. AEON looks at this place and sees nothing. Rest here. Nobody will find us."]],
	[["YOU","The trees are shining. There is no fire, and no wire. And my wounds feel better."],["NOVA","I feel better too. I did not know that I could."]]]

## Other people on the air. Each is heard once, when the walkie-talkie or radio
## answers, and only after the story has got that far: [chapter, who, words].
const AIR := [
	[1,"STRANGER","There are three of us on a church roof. We still sing at night. Can anyone hear us?"],
	[3,"FISHERMAN","Is anyone there? I tied my boat to a lamp post. A lamp post! There is a whole street under me."],
	[6,"A CHILD","Grandfather says, count the stars until someone answers. I am at nine hundred and twelve."],
	[9,"NURSE","This is the hill hospital. We are forty people and one goat. If you have clean water, you have friends here."],
	[12,"FISHERMAN","It is me again. I found the child who counts the stars. We are rowing to the hill."],
	[16,"AEON","This radio channel is not clean. Please stop hoping on it."],
	[19,"NURSE","We saw your fire from here! Forty two people cheered. The goat did not care."],
	[22,"A CHILD","Is it true that you have a nice robot? Can it count higher than me?"],
	[32,"NURSE","We are building boats. Tell us where to meet you."]]

static func next_voice(progress: Node) -> Array:
	for index in AIR.size():
		if int(progress.level)>=int(AIR[index][0]) and not progress.events.has("air:%d"%index):
			progress.events["air:%d"%index] = 1
			return AIR[index]
	return []

## Armed machines are on their way: said about 45 seconds before they arrive, by
## what the survivor should have in hand (robot_director.gd, main_task.gd).
const THREAT := {
	"PLASMA": [["NOVA","Warning. Armed machines are coming for us. Charge your suit and get your plasma ready."]],
	"GUN": [["NOVA","Warning. Armed machines are coming for us. Take your gun in hand and find cover."]],
	"SWORD": [["NOVA","Warning. Armed machines are coming for us. Draw your sword and stay close to cover."]],
	"BOW": [["NOVA","Warning. Armed machines are coming for us. Take your bow or spear and find cover."]],
}
