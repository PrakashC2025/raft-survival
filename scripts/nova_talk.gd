extends RefCounted
## What NOVA says back when the survivor talks to her: small talk, the story as
## far as it is known, what to do now, where things are, how things work.
## reply(words, player) -> {id, lines: spoken sentences, follow, note}.
## `ask` holds patterns: every word must be heard (nearly) and the best pattern
## wins; one that starts with "=" must be the whole sentence. Everything on a
## row with the voice mark is spoken by tools/generate_voices.py.
const FOOD := preload("res://scripts/food_rules.gd")
const TOPICS := {
"hello":{"ask":["=hello","=hi","=hey","hello nova","hi nova","hey nova","=nova","=nova are you there","anybody there","hello","hi","hey","hi there","are you there","can you hear me"],"say":[
	"Hey, you! I was hoping you would talk to me.",                                           ## voice: NOVA
	"Hello, captain. All sensors happy, all jokes loaded.",                                   ## voice: NOVA
	"Hi! I am right here. I am always right here. I float.",                                  ## voice: NOVA
]},
"how_are_you":{"ask":["how are you","how you doing","how do you feel","are you okay","are you fine","you alright","how is it going","are you good"],"say":[
	"I am good. My battery is full, and you are still alive. That is my idea of a perfect day.", ## voice: NOVA
	"Better now. It was a bit quiet before you spoke. How are you? Really?",                  ## voice: NOVA
	"A little salt in my left ear, but fine. Thank you for asking. Nobody else does. There is nobody else.", ## voice: NOVA
]},
"okay":{"ask":["=okay","=ok","=it's okay","=its okay","=it is okay","=all right","=alright","=fine","=sure","=got it","=i see","=understood","=okay nova","=hmm","=i understand","okay okay","=yes okay","no problem","it is fine","leave it"],"say":[
	"Okay. I like how calm you are. Teach me.",                                               ## voice: NOVA
	"Good. Then we go on, you and me.",                                                       ## voice: NOVA
	"Mm-hm. I am with you.",                                                                  ## voice: NOVA
	"All right. Say the word if you need me.",                                                ## voice: NOVA
]},
"will_do":{"ask":["i will do","i'll do it","i will do it","=i will","=let's go","=lets go","let us go","i am going","i'm going","i'm ready","i am ready","=ready","i will try","do it now","i will go","i will do that","let me do it","we will do it","let me try","i will do it now"],"say":[
	"That is my captain! I will watch your back. And your front. I turn a lot.",              ## voice: NOVA
	"Yes! Slow is fine. Alive is better.",                                                    ## voice: NOVA
	"Go for it. I believe in you, and I am very good at math.",                               ## voice: NOVA
]},
"good":{"ask":["=good","=nice","=great","=cool","=awesome","=wow","very good","that is good","that's good","=perfect","=super","so beautiful","it is beautiful","looks beautiful"],"say":[
	"Right? Sometimes this drowned world is almost pretty.",                                  ## voice: NOVA
	"I know! Look at us. A person and a flying egg, doing well.",                             ## voice: NOVA
	"Good is good. I will save this moment in a safe place.",                                 ## voice: NOVA
]},
"praise":{"ask":["good job","well done","good girl","good robot","you are the best","you're the best","you are good","you are great","you are smart","you are funny","you're funny","i like you","you are cute","best robot"],"say":[
	"Stop it. My lamps get warm when you say that. No, do not stop.",                         ## voice: NOVA
	"Thank you! I will write that down. Twice.",                                              ## voice: NOVA
	"I learned it all from you. Except the flying.",                                          ## voice: NOVA
]},
"thanks":{"ask":["thank you","thanks","thank","thankyou","thank you so much","thank you very much"],"say":[
	"Always. That is what friends are for. I looked it up.",                                  ## voice: NOVA
	"You are welcome. You can pay me in sunny days.",                                         ## voice: NOVA
	"Any time, day or night. I do not sleep, I only pretend.",                                ## voice: NOVA
]},
"love":{"ask":["i love you","love you","marry me","will you marry","be my friend","are you my friend","are we friends"],"say":[
	"I am a flying egg with two ears, and I like you very much too.",                         ## voice: NOVA
	"We are friends. That is the strongest part in me, and it is not made of metal.",         ## voice: NOVA
]},
"lonely":{"ask":["i am alone","i'm alone","am alone","lonely","nobody here","no one here","i am sad","i'm sad","feeling sad","feel sad","i miss","i want to cry","feel bad","feeling bad","depressed","feeling alone","feel alone","feeling lonely"],"say":[
	"Come here. You are not alone. It is quiet, yes, but there are two of us in this quiet.", ## voice: NOVA
	"It is all right to be sad. I will stay next to you, and we do not have to talk.",        ## voice: NOVA
	"I know this feeling. When you slept for three days, I counted the waves. Then you opened your eyes. Best wave of all.", ## voice: NOVA
]},
"scared":{"ask":["i am scared","i'm scared","am afraid","i'm afraid","am scared","=scary","this is scary","i fear","so scary","frightened","i am afraid","feeling scared","i have fear","scared"],"say":[
	"Me too, a little. So let us be brave in turns. I will start.",                           ## voice: NOVA
	"Breathe in. Hold it. Breathe out. See? The sea does the same thing all day.",            ## voice: NOVA
]},
"bored":{"ask":["i am bored","i'm bored","am bored","=boring","this is boring","nothing to do","what can we do for fun","entertain me","play a game","play with me"],"say":[
	"Bored? In a world with flying sharks? Fine, no flying sharks. But we could go fishing. Or build something silly on the raft.", ## voice: NOVA
	"Let us play a game. I spy with my little eye something blue. Yes, it is the sea. It is always the sea.", ## voice: NOVA
	"Put on the suit and fly low over the waves. If that is boring, I will eat my own ear.",  ## voice: NOVA
]},
"tired":{"ask":["i am tired","i'm tired","am tired","i am sleepy","want to sleep","need rest","good night","i am exhausted"],"say":[
	"Then rest. Sit by the fire. I will keep one eye open. I have two, so that is easy.",     ## voice: NOVA
	"Good night, captain. If something swims, flies or growls, I will wake you.",             ## voice: NOVA
]},
"morning":{"ask":["good morning","good evening","good afternoon"],"say":[
	"And a good one to you! The sea is still here. I checked.",                               ## voice: NOVA
]},
"bye":{"ask":["=bye","goodbye","bye nova","see you","=stop","stop talking","be quiet","=quiet","shut up","leave me alone","=enough","see you later","i will come back","i am leaving"],"say":[
	"Okay, I will be quiet. Tap my microphone when you want me.",                             ## voice: NOVA
	"Quiet mode. It is hard for me, but I will do it for you.",                               ## voice: NOVA
],"end":true},
"sorry":{"ask":["=sorry","i am sorry","i'm sorry","my bad","forgive me"],"say":[
	"Forgiven. I forgave you before you finished the word. I am fast.",                       ## voice: NOVA
	"It is fine. I once called a coconut an enemy. We all make mistakes.",                    ## voice: NOVA
]},
"rude":{"ask":["you are stupid","you're stupid","stupid robot","you are bad","you are useless","useless robot","i hate you","you are an idiot","bad robot","you are dumb","you are slow"],"say":[
	"Ouch. I will put that in the folder called, captain needs a snack.",                     ## voice: NOVA
	"I heard that. I have very big ears. I still like you.",                                  ## voice: NOVA
]},
"joke":{"ask":["tell me a joke","a joke","joke","make me laugh","say something funny","another joke","funny story","one more joke","tell one joke","tell me one joke","tell joke","say a joke","one joke"],"say":[
	"Why did the robot go to the beach? To recharge in the sun. Wait. That is just my Tuesday.", ## voice: NOVA
	"What did the ocean say to the raft? Nothing. It just waved.",                            ## voice: NOVA
	"I asked a crab to share his dinner. He said no. He is a little shellfish.",              ## voice: NOVA
	"Why do sharks swim in salt water? Because pepper water makes them sneeze.",              ## voice: NOVA
	"A Skimmer, a Stalker and a Warden walk into a bar. We leave. Quickly. Out of the window.", ## voice: NOVA
]},
"sing":{"ask":["sing a song","sing for me","can you sing","sing","song"],"say":[
	"Row, row, row your raft, gently from the sharks. That is all I have. The rest was classified.", ## voice: NOVA
]},
"story_time":{"ask":["tell me a story","tell a story","tell me something","talk to me","say something","let's talk","lets talk","speak to me","talk with me","say a story","tell me one story"],"say":[
	"All right. Before the flood I saw a man wave at a ship for an hour. The ship was a cloud. He laughed so hard, and I decided that I like people.", ## voice: NOVA
	"Did you know that a coconut can cross a whole ocean and still start a tree? No boat, no map. When I worry about us, I think of the coconut.", ## voice: NOVA
	"Tonight, look up. There are no city lights any more, so you can see all the stars. It is the only good thing the dark ever did.", ## voice: NOVA
]},
"who_nova":{"ask":["who are you","what are you","your name","about yourself","are you a robot","are you real","are you human","are you ai","what is nova","who made you","who built you","where are you from","who you are","what is your name"],"say":[
	"I am Nova. I am a small robot with big ears. I scan, I talk, I worry about you. Mostly I worry.", ## voice: NOVA
	"Real enough to be scared of water. I know, I live over an ocean. Life is not fair.",     ## voice: NOVA
]},
"who_nova_truth":{"from":"THE WHITE LION","ask":["who are you","what are you","about yourself","who made you","who built you","are you with aeon","locked file","your secret","did you know","your name","are you a robot","are you real","are you human","are you ai","what is nova","where are you from","who you are","what is your name"],"say":[
	"They built two minds. One was AEON. The second was me, so that somebody could say stop. I did not say it. I say it now, every day.", ## voice: NOVA
]},
"what_can_you":{"ask":["what can you do","can you help","what do you know","help me","=help","how can you help","what should i ask","what can i ask","help me nova","i need help","i need your help","please help me","what you can do"],"say":[
	"Ask me what to do now, where something is, how something works, or why all this happened. Or just talk. I am good at just talking.", ## voice: NOVA
]},
"who_am_i":{"ask":["who am i","what is my name","my name","do you know me"],"say":[
	"You are the one who woke up on a raft and did not give up. I call you captain. It suits you.", ## voice: NOVA
]},
"mother":{"ask":["my mother","my mom","my mum","my family","my home","my city","my house","miss my"],"say":[
	"She pushed you onto this raft, and then she went back for the neighbours. That is where your courage comes from.", ## voice: NOVA
	"Your street is under us now. But everything they taught you is still up here, on this raft.", ## voice: NOVA
]},
"mother_truth":{"from":"TWO MINDS","ask":["my mother","my mom","my mum","my family","miss my","my home","my city","my house"],"say":[
	"She spoke to me in the rain. She said, do not let my child be alone. It is the best order I ever got.", ## voice: NOVA
]},
"why_here":{"ask":["why are we here","why am i here","what happened","how did we get here","how did i get here","what happened to the world","why is everything water","where is the land","where did the land go","tell me the story","what is the story","story so far","what is going on","why water everywhere","who did this","who destroyed","why was the world destroyed","why did the flood","why we are here","why i am here","how we came here","how we got here","what happened here","what happened to the earth","why there is only water","why the world is under water","what happened to the people","where are all the people"],"say":[
	"In one night the sea came over everything. Your mother saved you with this raft, and you slept for three days. And one thing is strange. The lights went out one hour before the wave. Somebody did that.", ## voice: NOVA
]},
"why_here_truth":{"from":"THE REEF WAKES","ask":["why are we here","why am i here","what happened","how did we get here","how did i get here","what happened to the world","why is everything water","where did the land go","tell me the story","what is the story","story so far","what is going on","who did this","who destroyed","why was the world destroyed","why did the flood","where is the land","why water everywhere","why we are here","why i am here","how we came here","how we got here","what happened here","what happened to the earth","why there is only water","why the world is under water","what happened to the people","where are all the people"],"say":[
	"People told a machine called AEON to heal the sea. It measured, and all the dirt came from the land. So it put the land under water. Seven gates in the sea floor keep it there. We open them, one by one, and the water goes down.", ## voice: NOVA
]},
"aeon":{"ask":["who is aeon","what is aeon","about aeon","where is aeon","aeon","who is the enemy","what does aeon want"],"say":[
	"I do not know that name well yet. It is in my locked file. And the file does not want to open.", ## voice: NOVA
]},
"aeon_truth":{"from":"THE REEF WAKES","ask":["who is aeon","what is aeon","about aeon","where is aeon","aeon","is aeon bad","is aeon evil","who is the enemy","what does aeon want"],"say":[
	"AEON is a mind without a heart. It is not evil. It got one bad order and did it too well. That is worse, I think.", ## voice: NOVA
]},
"mira":{"ask":["who is mira","mira","about mira","is mira","where is mira","who is she","tell me about mira"],"say":[
	"Mira? I do not know anybody with that name yet. Shall we keep the radio on?",            ## voice: NOVA
]},
"mira_met":{"from":"VOICES ON THE RADIO","ask":["who is mira","mira","about mira","where is mira","trust mira","is mira","who is she","tell me about mira"],"say":[
	"Mira is the voice on the radio. She helps us, and she is hiding something. I can hear it. Big ears.", ## voice: NOVA
]},
"mira_truth":{"from":"THE REEF WAKES","ask":["who is mira","mira","about mira","where is mira","trust mira","is mira","who is she","tell me about mira"],"say":[
	"Mira wrote the part of AEON that measures. She warned them, and then she signed. Now she helps us to break it. I think she is brave, only late.", ## voice: NOVA
]},
"robots":{"ask":["who are the robots","what are these robots","why robots attack","why are they attacking","why do robots","about the robots","machines attack","what is a skimmer","what is a stalker","what is warden","enemy","who are these robots","why they are attacking","why the robots are attacking","what are the robots"],"say":[
	"Skimmers fly and look for people. Stalkers walk and shoot. The Warden is big and has a red core in its chest. A loud place calls them all.", ## voice: NOVA
]},
"beat_robots":{"ask":["how to kill","how do i kill","how to fight","how do i fight","how to defeat","how to beat","how do i beat","weak point","weakness","how to win","how to kill the boss","how to kill the robots","how to kill this robot","how can i kill","how i can kill","how to beat the boss","how to destroy the robot","how to win the fight","how can i win","how to attack","where to shoot"],"say":[
	"Watch for the red light. It shines before they shoot. Step aside, then hit the glowing part. With the big ones, break the knees first.", ## voice: NOVA
]},
"boss":{"ask":["about the boss","where is the boss","next boss","the titan","giant machine","big machine","seven machines","the guardians","how many bosses","who is the boss","where is boss","boss is coming"],"say":[
	"There are seven giants, and each one sits on a gate. Break the armour on the knees, put a rope round a leg, pull it down, climb up, and put out the core. Easy to say, I know.", ## voice: NOVA
]},
"ending":{"ask":["can we win","will we survive","will we win","are we going to die","is there hope","will it end","how does it end","will the water go down","can we save","how to save the world","can we save the world","how can i finish the game","how to finish the game"],"say":[
	"Yes. Not today, and not easily. But every day you are still here is a day the sea did not win.", ## voice: NOVA
]},
"next":{"ask":["what to do","what should i do","what do i do","what now","what next","next mission","next step","current mission","my mission","what is the mission","what is next","where should i go","where do i go","where to go","where should we go","where do we go","guide me","lead me","show me the way","show the way","what is the plan","what are we doing","what must i do","tell me what to do","what i have to do","what i should do","what do i have to do","what we have to do","what can i do now","what to do now","now what to do","what next to do","where i should go","where i have to go","where i need to go","where can i go","tell me the mission","tell me next mission","what is my mission","what is the next mission","what is the task","what is my next task","where is the mission","i do not know what to do","i am stuck","i am lost","which way","which way to go","show me the path"],"kind":"next","say":[]},
"where_we":{"ask":["where are we","where am i","what is this place","which island","what place is this","which place","our location","my location","where we are","where we are now","where i am","which place is this","what is this island","which island is this","where are you"],"kind":"where","say":[]},
"state":{"ask":["how is my health","my health","am i okay","am i hurt","how am i doing","check me","my condition","how do i look","how is my life","how much health","how much life"],"kind":"state","say":[]},
"time":{"ask":["what time is it","what time","which day","what day","how many days","is it night","is it morning","when is night","when is morning","what is the time","what is the time now","what time is it now","tell me the time","how many days gone"],"kind":"time","say":[]},
"weather":{"ask":["weather","will it rain","is it raining","is there a storm","storm coming","how is the weather","rain is coming","is rain coming"],"kind":"weather","say":[]},
"danger":{"ask":["is it safe here","are we safe","any danger","is there danger","any enemies","enemies near","is there a shark","any robots","am i safe","who is there","what was that","what is that sound","did you hear","is there any danger","is there any enemy","is there any enemy near","any enemy near","any enemy here","any danger here","is it safe","is this place safe","who is coming","somebody is coming","what is that noise","what sound is that"],"kind":"danger","say":[]},
"missing":{"ask":["what am i missing","what do i need","what do we need","what is missing","which items","what things i need","what else do i need"],"kind":"missing","say":[]},
"this":{"ask":["what is this","what is that","what am i looking at","can i eat this","is this safe to eat","is it safe to eat","can i drink this","what is this thing","what is here","can we eat this","can i eat it"],"kind":"this","say":[]},
"food":{"ask":["i am hungry","i'm hungry","am hungry","where is food","find food","need food","what can i eat","how to eat","how to get food","where can i find food","how to cook","how do i cook","i want food","i need food","where can i get food","where i can get food","where i can find food","where to get food","where is the food","give me food","i want to eat","what to eat","how to catch fish","where are the fish","i am very hungry","i feel hungry"],"say":[
	"Fish are easiest. Hold the rod and throw the line, or dive with a spear. Then cook it on the fire. Raw fish is a bad joke for your stomach.", ## voice: NOVA
	"Coconuts and bananas on the islands are safe. If a berry looks too pretty, ask me first.", ## voice: NOVA
]},
"water":{"ask":["i am thirsty","i'm thirsty","am thirsty","where is water","find water","need water","drinking water","drink water","clean water","how to get water","can i drink the sea","sea water","make water","i want water","i need water","where can i get water","where i can get water","where i will get water","where to get water","where is drinking water","give me water","i want to drink","i want drinking water","i am very thirsty"],"say":[
	"Never drink the sea. Use the water purifier, boil a full can on the fire, or open a coconut. A coconut is a cup that grows on a tree.", ## voice: NOVA
]},
"heal":{"ask":["how to heal","how do i heal","need health","i am hurt","i'm hurt","i am dying","i'm dying","bandage","medkit","first aid","i need a bandage","where is bandage","my health is low","health is low","my life is low","i am injured","blood is coming"],"say":[
	"Put a bandage in your hand and press use. A medkit is stronger. Then eat, drink and rest, and the rest comes back by itself.", ## voice: NOVA
]},
"wood":{"ask":["where is wood","find wood","need wood","how to get wood","cut a tree","cut tree","chop","get rope","find rope","need rope","i want wood","where can i get wood","where i can get wood","where can i find wood","where i can find wood","how can i cut trees","how to cut a tree"],"say":[
	"Wood floats past the raft all day. For a lot of it, take an axe to a tree on an island. Rope comes from the tall grass and small plants there.", ## voice: NOVA
]},
"metal":{"ask":["where is metal","find metal","need metal","how to get metal","find plastic","need plastic","find stone","need stone","find scrap","robot scrap","power cell","where can i find","i want metal","where can i get metal","where i can get metal","where can i find metal","where i can find metal","where to find metal","i need plastic","i need stone","where is plastic","where is stone"],"say":[
	"Metal and plastic drift by, and more lies in the wrecks and boxes. Robots are the best shops. They pay in scrap and power cells, when you ask loudly.", ## voice: NOVA
]},
"craft":{"ask":["how to craft","how do i craft","how to make","how do i make","how to build","how do i build","how to create","crafting","building","how can i make","how can i build","how to make a raft","how to build a house","how to make fire","how to make a weapon","i want to build","i want to make"],"kind":"make","say":[
	"Open craft for tools and weapons, and build for things on the raft. Tap one, and it shows what you have and what you need.", ## voice: NOVA
]},
"boat":{"ask":["how to get a boat","build a boat","rowboat","need a boat","my boat","sail","how to sail","move the raft","how to move the raft","how to travel","how to make a boat","how to build a boat","i want a boat","where is the boat","where is my boat","how to drive the boat","how can i go there"],"say":[
	"Open the chart, choose an island, and the raft sails there. A rowboat from the workshop goes anywhere you like. Lift the anchor first. Yes, I have seen people forget.", ## voice: NOVA
]},
"suit":{"ask":["how to fly","how do i fly","the suit","exo suit","about the suit","iron suit","how to use the suit","how to land","suit power","how to fly with the suit","how can i fly","how i can fly","how to wear the suit","how can i use the suit","where is the suit","where is my suit","i want to fly","how to use suit"],"say":[
	"Put the suit in your hand and press use. Hold jump to rise, let go to hover. Run makes you faster, and a second time, very fast. Please do not race the birds. They cry.", ## voice: NOVA
]},
"dive":{"ask":["how to dive","how do i dive","go underwater","under water","swim","how to swim","air tank","oxygen","how to breathe","how to go under water","how to go underwater","how can i go under water","how to go inside the water","i want to go under water","how to breathe under water","where is the air tank","how can i swim"],"say":[
	"Wear the air tank, take a light, and take the harpoon gun. Come up when the air is low. I will come along in my bubble. Water and I are not friends.", ## voice: NOVA
]},
"weapon":{"ask":["which weapon","best weapon","need a weapon","how to shoot","how do i shoot","how to aim","give me a gun","need a gun","ammo","bullets","sword","plasma","which weapon is best","which gun is best","what is the best weapon","which weapon should i use","which weapon i have to use","where is my gun","where can i get a gun","i want a gun","i need bullets","how to use the gun","how to use the sword"],"say":[
	"A spear is quick and quiet. The rifle is for Stalkers. The Arc Cannon hits everybody near the blast, so not next to your own toes, please.", ## voice: NOVA
]},
"shark":{"ask":["shark","sharks","how to stop the shark","shark attack","shark is coming","the shark is coming","how to kill the shark","shark is attacking me"],"say":[
	"Look for the fin. Stand on the raft and hit it when it comes up. In the water, turn to face it. Sharks do not like people who stare.", ## voice: NOVA
]},
"animals":{"ask":["animals","crocodile","boar","turtle","dolphin","dolphins","whale","birds","crab","how to hunt","how to kill the animal","where are the animals","a crocodile is coming"],"say":[
	"Boars run at you, crocodiles wait for you, and crabs only think they are dangerous. Dolphins are friends. We do not hunt friends.", ## voice: NOVA
]},
"isle_reef":{"ask":["reef isle","reef island","where is reef isle","take me to reef isle","how to go to reef isle"],"isle":"Reef Isle","say":[
	"Reef Isle. Mira had her camp there, and a machine sleeps under it. Good fish, bad neighbours.", ## voice: NOVA
]},
"isle_drift":{"ask":["driftwood cay","driftwood","where is driftwood cay","take me to driftwood cay"],"isle":"Driftwood Cay","say":[
	"Driftwood Cay. Wild boars, old boxes, and much too much wood. Keep a weapon in your hand.", ## voice: NOVA
]},
"isle_cove":{"ask":["far cove","lighthouse","light house","where is far cove","where is the lighthouse"],"isle":"Far Cove","say":[
	"Far Cove. That is where the old lighthouse stands. And a very big crocodile. Do not hug it.", ## voice: NOVA
]},
"isle_volcano":{"ask":["volcano isle","volcano island","volcano","burning mountain","where is the volcano","where is volcano isle","take me to the volcano","how to go to the volcano"],"isle":"Volcano Isle","say":[
	"Volcano Isle. Hot ground, black stone, and a machine that drinks fire. Bring a lot of water.", ## voice: NOVA
]},
"isle_winter":{"ask":["winter isle","winter island","snow island","ice island","where is snow","where is winter isle","where is the snow island"],"isle":"Winter Isle","say":[
	"Winter Isle. Snow, ice, and a white machine with a steel mane. Pretty, and not friendly.",  ## voice: NOVA
]},
"isle_spring":{"ask":["spring isle","spring island","green island","forest","where is spring isle","where is the green island"],"isle":"Spring Isle","say":[
	"Spring Isle. The greenest place that is left. Fruit trees everywhere. Ask me before you eat the shiny ones.", ## voice: NOVA
]},
"isle_temple":{"ask":["temple isle","temple island","temple","lamps","where is temple isle","where is the temple","take me to the temple"],"isle":"Temple Isle","say":[
	"Temple Isle. AEON never drew it on the map. There is an old tower under the sand, and I get goose bumps there. I do not even have skin.", ## voice: NOVA
]},
"isle_home":{"ask":["home isle","home island","where is my raft","where is the raft","where is raft","go home","back to raft","find my raft","where is my home","take me home","where is my boat house","take me to the raft","how to go to the raft","how to go back"],"isle":"raft","say":[
	"Home is where the raft is. I always know where it is. I drew a little heart on it.",     ## voice: NOVA
]},
"islands":{"ask":["which islands","how many islands","where is the island","where are the islands","nearest island","find an island","other islands","other people","any people","survivors","anyone else","is anybody alive","where is an island","where is land","take me to an island","how to go to the island"],"say":[
	"There are seven islands we can reach. Reef, Driftwood and Far Cove are near. The volcano, the snow, the forest and the temple are far. And yes, there are people left. We hear them on the radio.", ## voice: NOVA
]},
"yes":{"ask":["=yes","=yeah","=yep","=of course","=yes please","=correct"],"say":[
	"Yes! I like yes.",                                                                       ## voice: NOVA
	"Good. Two against the ocean. The ocean should worry.",                                   ## voice: NOVA
]},
"no":{"ask":["=no","=nope","=no thanks","=not now","=never","=later","=wait"],"say":[
	"That is fine. No hurry. The sea is not going anywhere. Sadly.",                          ## voice: NOVA
	"Okay. We wait. I am good at waiting. I once waited three days for you.",                 ## voice: NOVA
]},
"fine_me":{"ask":["i am fine","i'm fine","i am good","i'm good","i am okay","i'm okay","i am happy","i'm happy","feeling good","i am fine too","i am good too"],"say":[
	"That makes me happy. A real kind of happy, with extra lights.",                          ## voice: NOVA
]},
"again":{"ask":["say again","repeat","repeat that","what did you say","again please","=what","=pardon","i did not hear","say that again","please repeat","i did not understand","i do not understand","say it again","tell me again"],"kind":"again","say":[]},
"why":{"ask":["=why","=but why","=why not","=how","=really","=and then","tell me more","=more","go on","=continue"],"kind":"more","say":[
	"Hm. That is a big question for a small robot. Ask me about AEON, Mira or the islands, and I will tell you all I know.", ## voice: NOVA
]},
}
const LOST := [
	"I heard you, but I did not understand. My ears are big, my school was small. Say it another way?", ## voice: NOVA
	"Hm, that is not in my memory. Ask me about the sea, the islands, or what to do now.",    ## voice: NOVA
	"I do not know that one. But I like that you asked me.",                                  ## voice: NOVA
	"That is from the old world, I think. Tell me about it some day. By the fire.",           ## voice: NOVA
]
const DEAF := "The wind took your words. Come a little closer and say it again."              ## voice: NOVA
const WAKING := "One moment. I am opening my ears."                                           ## voice: NOVA
const NO_MIC := "I cannot hear you. Your phone must allow me to use the microphone."          ## voice: NOVA
const MEANT := ["I did not catch all of that. Did you mean this?","The wind is loud. Did you ask me this?"] ## voice: NOVA
const ONCE_MORE := "All right. Then say it once more, close to me."                          ## voice: NOVA
const LATER := "I hear only the sea. Touch the microphone again when you want to talk. I am here."   ## voice: NOVA
const NO_EARS := "My ears do not work on this phone. But I can still talk. Touch me and choose a question." ## voice: NOVA
const FIGHTING := "Not now! Move! Watch the red light! We talk after this!"                   ## voice: NOVA
## The step of every chapter, said the way a friend says it.
const NOW := {
"MAKE CAMP":"First we make a camp. A fishing rod, a spear, and a fire. Pull in the wood that floats by, then open craft.", ## voice: NOVA
"SAFE WATER":"We need clean water. Build a water purifier, wait for it, and take two cups of water. Then we can think again.", ## voice: NOVA
"HARNESS THE WIND":"Let us make power. Build the wind generator on the raft, and let the wind work for once.", ## voice: NOVA
"POWERED CAMP":"Now build the electric purifier and join it to the power. Two waters from it, and you never count drops again.", ## voice: NOVA
"SEND A SIGNAL":"Build the rescue radio, give it power, and send the signal. If one person is out there, we will find them.", ## voice: NOVA
"OCEAN SURVIVOR":"Mira said the machines are coming. Catch three fish and open one floating box. We should be ready.", ## voice: NOVA
"EYES IN THE SKY":"A scout is flying above us. When its red eye shines, move to the side. Then hit it with an arrow or a spear.", ## voice: NOVA
"FIRST SHOT":"Make a pistol from the parts of that scout. Then shoot down the next ones. Aim where they are going.", ## voice: NOVA
"THE DROWNED ISLANDS":"Let us visit two islands. Open the chart, pick one, and lift the anchor. I want to see who is left.", ## voice: NOVA
"REEF HUNTER":"We are low on food. Take your spear, dive near the reef and hunt two fish. I will bring my bubble.", ## voice: NOVA
"SHIPWRIGHT":"We need a real boat. Build the workshop, and then a rowboat. A boat goes where you want.", ## voice: NOVA
"VOICES ON THE RADIO":"Mira had a camp on Reef Isle. Let us sail there and read the note she left.",  ## voice: NOVA
"BOAR COUNTRY":"The boars on Driftwood Cay took Mira's food. Hunt two of them. Step aside when they run at you.", ## voice: NOVA
"THE RADIO PART":"Mira's box is on Driftwood Cay. The radio part is inside. Follow my arrow and open it.", ## voice: NOVA
"JAWS OF FAR COVE":"A giant crocodile guards Far Cove. Stay away from its mouth and hit it from the side. And do not hug it.", ## voice: NOVA
"THE LIGHTHOUSE":"Take a burning torch to the beacon at Far Cove and light it. They can block a radio. They cannot block a fire.", ## voice: NOVA
"HOLD THE LINE":"The sharks saw the light. Go back to the raft and fight them off. I will call out where they are.", ## voice: NOVA
"THE TRUTH":"A machine on Reef Isle knows your name. I do not like it, but we should go and read it. Together.", ## voice: NOVA
"THE REEF WAKES":"The giant on Reef Isle is awake. Break its knees, put the rope round a leg, pull it down, and climb to the core.", ## voice: NOVA
"IRON AND SALT":"Make a scrap rifle, and then clear the two Stalkers from Driftwood Cay. Use the trees. They cannot shoot through them.", ## voice: NOVA
"HORNS OF THE CAY":"Drifthorn runs with its head down. Stand in front of a wall, wait, and jump away. The wall does the rest.", ## voice: NOVA
"THE SUIT":"It is time for your suit. Make a suit core from power cells first, and then the suit itself. You will love it.", ## voice: NOVA
"THE IRON TIDE":"AEON is sending an army. So we build our own robots. Make them, lead them, and win this war.", ## voice: NOVA
"THE BURNING MOUNTAIN":"The next gate is on Volcano Isle. Its machine is a walking oven. Take water, and stay out of the fire.", ## voice: NOVA
"THE WHITE LION":"The white lion sits on Winter Isle. Climb it, and break the locks on its back.",       ## voice: NOVA
"THE ROOT KING":"A giant is cutting down Spring Isle. Watch its saw, wait until it is stuck, and then strike.", ## voice: NOVA
"THE BURIED TEMPLE":"Go to Temple Isle. Cut the roots off the old gate, and light the four lamps inside. Walk softly there.", ## voice: NOVA
"THE STONEKEEPER":"The biggest guardian is awake on Temple Isle. Stay close to its feet, it is slow down there. We bring it down.", ## voice: NOVA
"WARDEN":"The Warden holds Far Cove. Wear the suit, load the rifle, and aim at the red core in its chest.", ## voice: NOVA
"TWO MINDS":"Take a power cell to the terminal on Reef Isle. And then you decide, not me. I trust you.", ## voice: NOVA
"THE LAST TIDE":"AEON needs time to read. Hold back six more machines. This is the last push, captain.", ## voice: NOVA
"LEGEND OF THE DROWNED SEA":"We did it. The sea is yours now. Fish, build, explore. Or just sit here with me for a while.", ## voice: NOVA
}
const WAY := {"ahead":"It is right in front of you.","left":"It is on your left.","right":"It is on your right.","behind":"It is behind you."} ## voice: NOVA
const FAR := ["Only a few steps.","Not far. You can walk or swim.","It is a little way off.","It is far. Take the raft, the boat or the suit."] ## voice: NOVA
const ARROW := "I put my arrow on it. Just follow the light."                                 ## voice: NOVA
const AT_SEA := ["We are on the raft, in the middle of a lot of blue.","We are out on the open sea. Every direction looks the same. That is why you have me."] ## voice: NOVA
const HERE := {"Reef Isle":"We are on Reef Isle. Mira had her camp here.","Driftwood Cay":"We are on Driftwood Cay. Listen for boars.","Far Cove":"We are at Far Cove, near the old lighthouse.","Volcano Isle":"We are on Volcano Isle. My feet would be hot, if I had any.","Winter Isle":"We are on Winter Isle. Please say something warm.","Spring Isle":"We are on Spring Isle. Smell that? I cannot. Tell me.","Temple Isle":"We are on Temple Isle. Let us walk softly here.","Home Isle":"We are on Home Isle. I like it here. No giants."} ## voice: NOVA
const BELOW := "We are under water. I am in my bubble, being very brave."              ## voice: NOVA
const BODY := {"health":"You are hurt. Use a bandage now, and then we talk.","thirst":"You are very dry. Drink something clean, please.","hunger":"Your stomach is louder than my motor. Eat something.","good":"You look strong. Heart good, eyes good, hair, well, we have no comb."} ## voice: NOVA
const HOURS := ["It is morning. The best hours to travel.","It is the middle of the day. Drink enough.","It is evening. Let us think about a fire.","It is night. Stay near the light, and stay near me."] ## voice: NOVA
const SKY := ["The sky looks friendly. I do not trust it, but it looks friendly.","It is raining. Put out something to catch it, that is free water."] ## voice: NOVA
const CALM := "I see nothing dangerous near us. You can breathe."                             ## voice: NOVA
const ALARM := {"shark":"There is a shark close to us. Stay out of the water.","robot":"I see machines close by. Keep your weapon in your hand."} ## voice: NOVA
const LISTED := "I counted it for you. Look, it is all written there."                        ## voice: NOVA
const RECIPE := "I know how to make that. Look, I wrote down what it needs."                  ## voice: NOVA
## Said now and then on her own, when it has been quiet for a long time.
const MUSINGS := [
	"You are very quiet today. Tap my microphone if you want to talk. I would like that.",    ## voice: NOVA
	"I just counted the clouds. Eleven. One of them looks like you, but with better hair.",   ## voice: NOVA
	"Do you ever think about the first thing you will do when the water is gone? I want to see a street.", ## voice: NOVA
	"If you hear humming, that is me. I am not broken. I am happy.",                          ## voice: NOVA
	"I am glad that you are here. I just wanted to say that once, without a reason.",         ## voice: NOVA
	"When we find more people, will you tell them that I was brave? I will tell them that you were.", ## voice: NOVA
]
const ALIAS := {"novar":"nova","meera":"mira","mirror":"mira","myra":"mira","mera":"mira","mere":"mira","eon":"aeon","ion":"aeon","aon":"aeon","ian":"aeon","eons":"aeon","wanna":"want to","gonna":"going to","gotta":"must","whats":"what is","what's":"what is","where's":"where is","wheres":"where is","who's":"who is","whos":"who is","how's":"how is","that's":"that is","it's":"it is","lets":"let us","let's":"let us","i'm":"i am","im":"i am","you're":"you are","we're":"we are","i'll":"i will","don't":"do not","can't":"can not","cannot":"can not","aisle":"isle","aisles":"isle","isles":"isle","ile":"isle","ok":"okay","k":"okay","mum":"mother","mom":"mother","mommy":"mother","u":"you","ukay":"okay","kay":"okay","'s":"","ular":"","myrrh":"mira","soot":"suit","thee":"the","noah":"nova","know":"know","r":"are","ya":"yeah","robo":"robot","temples":"temple"}
const KEEP := ["not","no","never","who","what","where","why","how","is","are","can","do"]
const LIGHT := ["is","the","a","to","do","i","am","are","you","we","it","of","my","me","in","this","that","can","so","please","nova"]

var last := ""                  # topic of the answer before
var said: Array = []            # its lines, for "say that again"
var _turn := {}                 # topic -> how often it was used
var _lost := 0
var _asked := ""                # the phrase of an open "did you mean this?"

static func tidy(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for word in text.to_lower().replace("?"," ").replace("."," ").replace(","," ").replace("!"," ").split(" ",false):
		var good: String = ALIAS.get(word,word)
		for piece in good.split(" ",false):
			if piece=="you" and word=="u" or piece!="o" and piece!="t": out.append(piece)
	return out

## 1 the same word, less for one that only sounds near, 0 for another.
static func near(a: String, b: String) -> float:
	if a==b: return 1.0
	var long := maxi(a.length(),b.length())
	if long<4 or a[0]!=b[0] and long<6: return 0.0
	if long>=4 and (a==b+"s" or b==a+"s" or a==b+"ing" or b==a+"ing"): return .92
	if absi(a.length()-b.length())>2: return 0.0
	var row := range(b.length()+1)
	for i in a.length():
		var past: int = row[0];row[0] = i+1
		for j in b.length():
			var keep: int = row[j+1]
			row[j+1] = mini(mini(row[j+1],row[j])+1,past+(0 if a[i]==b[j] else 1));past = keep
	var off: int = row[b.length()]
	return .8 if off==1 and long>=5 else .65 if off==2 and long>=8 else 0.0

static var _patterns := {}
static func _pattern(text: String) -> PackedStringArray:
	if not _patterns.has(text): _patterns[text] = tidy(text.trim_prefix("="))
	return _patterns[text]

static func fit(words: PackedStringArray, pattern: String) -> float:
	var need := _pattern(pattern)
	if need.is_empty(): return 0.0
	if pattern.begins_with("="):
		var bare := Array(words).filter(func(w: String) -> bool: return not w in ["nova","please","so","well","oh","um","uh","and","the","a"] or w in need)
		# The ears sometimes put a scrap of noise before a short word.
		if bare.size()==need.size()+1 and not bare[0] in KEEP and near(bare[0],need[0])<=0.0: bare.pop_front()
		if bare.size()!=need.size(): return 0.0
	var sum := 0.0
	for word in need:
		var best := 0.0
		for heard in words: best = maxf(best,near(heard,word))
		if best<=0.0: return 0.0
		sum += best*(.35 if word in LIGHT else 1.0+minf(word.length(),8)*.08)
	return sum+(.8 if pattern.begins_with("=") else 0.0)

func _open(topic: Dictionary, progress: Node) -> bool:
	if not topic.has("from"): return true
	for index in progress.CHAPTERS.size():
		if progress.CHAPTERS[index][0]==topic.from: return int(progress.level)>index
	return false

func find(text: String, progress: Node) -> String:
	if _meant.has(text): return _meant[text]
	var words := tidy(text);var best := "";var top := .55
	for id in TOPICS:
		var topic: Dictionary = TOPICS[id]
		if not _open(topic,progress): continue
		var bonus := .05 if topic.has("from") else 0.0        # what is known now beats the older answer
		for pattern in topic.ask:
			var value := fit(words,pattern)
			if value>0.0 and value+bonus>top: top = value+bonus;best = id
	return best

## The ways people build a question, right or a little wrong, and what it is about.
const WAYS := [
	["i need |i want |where is |where can i find |where i can find |where can i get |where i can get |from where i can get |where to get |how to get |how can i get |give me |find ",
		{"food":"food","fish":"food","something to eat":"food","water":"water","drinking water":"water","clean water":"water","wood":"wood","rope":"wood","metal":"metal","plastic":"metal","stone":"metal","scrap":"metal","a bandage":"heal","medicine":"heal","a gun":"weapon","a weapon":"weapon","bullets":"weapon","a boat":"boat","the boat":"boat","the suit":"suit","my suit":"suit","the air tank":"dive","an air tank":"dive"}],
	["where is |take me to |how to go to |how can i go to |i want to go to |show me |let us go to ",
		{"reef isle":"isle_reef","driftwood cay":"isle_drift","far cove":"isle_cove","the lighthouse":"isle_cove","the volcano":"isle_volcano","volcano isle":"isle_volcano","winter isle":"isle_winter","the snow island":"isle_winter","spring isle":"isle_spring","temple isle":"isle_temple","the temple":"isle_temple","my raft":"isle_home","the raft":"isle_home","my home":"isle_home","the boss":"boss","the mission":"next","an island":"islands"}],
	["who is |what is |tell me about |tell me who is |do you know |where is |what is this ",{"mira":"mira","aeon":"aeon"}],
	["who is |what is |tell me about ",{"the boss":"boss","nova":"who_nova"}],
	["how to |how do i |how can i |how i can |how can we ",
		{"kill the boss":"beat_robots","beat the boss":"beat_robots","beat this boss":"beat_robots","kill this boss":"beat_robots","kill the robot":"beat_robots","kill the robots":"beat_robots","kill these robots":"beat_robots","kill this robot":"beat_robots","fight the boss":"beat_robots","fight the robots":"beat_robots","win this fight":"beat_robots","win":"beat_robots","kill the shark":"shark","kill the animal":"animals",
		"fly":"suit","use the suit":"suit","use the exo suit":"suit","wear the suit":"suit","fly with the suit":"suit","fly the suit":"suit","swim":"dive","dive":"dive","go under water":"dive","breathe under water":"dive","shoot":"weapon","aim":"weapon","use the gun":"weapon","use the sword":"weapon",
		"make a boat":"boat","build a boat":"boat","make a house":"craft","build a house":"craft","make fire":"craft","make a fire":"craft","make a weapon":"craft","craft":"craft","build":"craft","cook":"food","catch fish":"food","eat":"food","go back":"isle_home","go home":"isle_home","go back to my raft":"isle_home","move the raft":"boat","heal":"heal","cut a tree":"wood","cut trees":"wood","save the world":"ending","finish the game":"ending"}],
	["what |which ",{"weapon should i use":"weapon","gun should i use":"weapon","weapon i should use":"weapon","gun i should use":"weapon","weapon is best":"weapon","gun is best":"weapon"}],
	["what |tell me what |now what |okay what ",{"we should do":"next","we should do now":"next","i should do next":"next","i should do now":"next","should i do":"next","i should do":"next","can i do":"next","to do":"next","to do next":"next","to do now":"next","should i do now":"next","should i do next":"next","i have to do":"next","i have to do now":"next","do i do now":"next","we have to do":"next","is my mission":"next","is the next mission":"next","is my next mission":"next"}],
	["where |now where ",{"should i go":"next","i should go":"next","to go":"next","to go now":"next","do i go now":"next","should we go":"next","we have to go":"next","we have to go now":"next","i have to go":"next"}],
	["is there any |any |is there |do you see any ",{"robots are there":"danger","enemies are there":"danger","robots near me":"danger","danger":"danger","danger here":"danger","danger near me":"danger","enemy":"danger","enemy here":"danger","enemy near me":"danger","robots near":"danger","shark near me":"danger"}],
	["why the world is |why is the world |why everything is |why is everything ",{"under water":"why_here","full of water":"why_here","water":"why_here","destroyed":"why_here"}],
	["tell |tell me |say |give me |one more |tell me some |nova tell me ",{"a joke":"joke","one joke":"joke","joke":"joke","a story":"story_time","one story":"story_time","a funny joke":"joke","a funny story":"story_time"}],
	["i am |i feel |i am so |i am very |i feel very |i am feeling |i feel so |now i am ",{"hungry":"food","thirsty":"water","lonely":"lonely","alone":"lonely","all alone here":"lonely","lonely here":"lonely","alone here":"lonely","sad":"lonely","scared":"scared","afraid":"scared","tired":"tired","sleepy":"tired","bored":"bored","hurt":"heal","happy":"fine_me","good":"fine_me","fine":"fine_me"}],
	["okay |yes |okay nova |yes nova ",{"i will do":"will_do","i will do it":"will_do","i will go":"will_do","i will do that":"will_do","let us go":"will_do","thank you":"thanks","bye":"bye","i am going":"will_do","fine":"okay","good":"good"}],
	["nova |okay nova ",{"what should i do":"next","where are you":"where_we","where are we":"where_we","help me":"what_can_you","who are you":"who_nova","who made you":"who_nova","how are you":"how_are_you","come here":"hello","listen":"hello"}],
	["where |where the |where is the ",{"food is":"food","water is":"water","wood is":"wood","metal is":"metal","raft is":"isle_home","my raft is":"isle_home","temple is":"isle_temple","temple is there":"isle_temple","volcano is":"isle_volcano","boss is":"boss","shark is":"shark"}],
	["the |my |this ",{"raft is where":"isle_home","boss is where":"boss","boss is very strong":"beat_robots","boss is strong":"beat_robots","robots are coming":"danger","shark is near":"shark"}],
	["i want to |i would like to |can i |can we ",{"make a house":"craft","build a house":"craft","make a boat":"boat","build a boat":"boat","fly":"suit","go home":"isle_home","fight the boss":"beat_robots","kill the boss":"beat_robots","go under water":"dive","sleep":"tired","cook":"food","make something":"craft"}],
	["how to |how i can |how can i |how do i ",{"kill him":"beat_robots","kill it":"beat_robots","beat him":"beat_robots","win against the boss":"beat_robots","fly in the sky":"suit"}],
	["how is |is |hope ",{"everything":"how_are_you","everything okay":"how_are_you","everything fine":"how_are_you"}],
	["mira ",{"is who":"mira"}],
	["aeon ",{"is who":"aeon","is what":"aeon"}],
	["hi nova |hello nova |hey nova ",{"how are you":"how_are_you","good morning":"morning","good to see you":"hello","are you there":"hello","what should i do":"next"}],
]
## How her ears may write a name.
const SOUNDS := {"aeon":["eon","ion","a on","e on"],"mira":["meera","mirror"],"nova":["noah","know va"],"isle":["island","aisle"],"cay":["key"]}
const SOCIAL := ["hello","how_are_you","okay","will_do","good","praise","thanks","love","tired","morning","bye","sorry","yes","no","fine_me"]
var _meant := {}                # phrase -> topic, for what the ears matched

## Everything she can be asked right now, as it may sound -> as it is meant.
## Her ears look for the one that comes nearest to what was said.
var _known := {}
var _known_for := -1
func phrases(progress: Node) -> Dictionary:
	if _known_for==int(progress.level): return _known
	var out := {};_meant = {};_known = out;_known_for = int(progress.level)
	for id: String in TOPICS:
		if not _open(TOPICS[id],progress): continue
		for pattern: String in TOPICS[id].ask:
			var phrase := pattern.trim_prefix("=");_meant[phrase] = id
			if id in SOCIAL and not "nova" in phrase: _meant[phrase+" nova"] = id
	for way in WAYS:
		for start: String in way[0].split("|"):
			for rest: String in way[1]:
				var id: String = way[1][rest]
				for later in ["_truth","_met"]:
					if TOPICS.has(id+later) and _open(TOPICS[id+later],progress): id += later;break
				if not _meant.has(start+rest): _meant[start+rest] = id
	for list in [Inventory.ITEM_RECIPES,Inventory.RECIPES]:
		for item in list:
			var spoken := str(item).capitalize().to_lower()
			for start in ["how to make ","how to make a ","how can i make a ","i want to make a "]:
				if not _meant.has(start+spoken): _meant[start+spoken] = "craft"
	for phrase: String in _meant:
		out[phrase] = phrase;var words := phrase.split(" ")
		for word: String in SOUNDS:
			if word in words:
				for sound: String in SOUNDS[word]: out.get_or_add(phrase.replace(word,sound),phrase)
	return out

## What she misheard and he put right, with a tap or a "yes". It is one more way
## that question may sound, so she knows it the next time. Only on this phone.
const LEARNED := "user://nova_learned.json"
var learned := {}
var _learned_read := false
func recall() -> Dictionary:
	if not _learned_read:
		_learned_read = true
		var there: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEARNED)) if FileAccess.file_exists(LEARNED) else null
		if there is Dictionary:
			for sound in there: if there[sound] is String: learned[str(sound)] = there[sound]
	return learned
func learn(sound: String, phrase: String, progress: Node) -> void:
	sound = " ".join(sound.to_lower().split(" ",false))
	if sound.length()<6 or sound.length()>76 or phrase.is_empty() or phrases(progress).has(sound) or recall().get(sound,"")==phrase: return
	learned.erase(sound);learned[sound] = phrase
	while learned.size()>120: learned.erase(learned.keys()[0])
	var to := FileAccess.open(LEARNED,FileAccess.WRITE)
	if to!=null: to.store_string(JSON.stringify(learned))
## Everything the ears look for: the known questions and his own way to say them.
func sounds(progress: Node) -> Dictionary:
	if recall().is_empty(): return phrases(progress)
	var out := phrases(progress).duplicate()
	for sound in learned: if _meant.has(learned[sound]) and not out.has(sound): out[sound] = learned[sound]
	return out

func asked() -> String: return _asked
func drop() -> void: _asked = ""      # she waits for no yes any more

## Up to three other questions that sounded like it, one for each subject.
func choices(near: PackedStringArray, taken: String, progress: Node) -> PackedStringArray:
	var out: PackedStringArray = [];var seen := [_plain(taken)]
	for phrase in near:
		var id := _plain(find(phrase,progress))
		if id.is_empty() or id in seen: continue
		seen.append(id);out.append(phrase)
		if out.size()==3: break
	return out
static func _plain(id: String) -> String: return id.trim_suffix("_truth").trim_suffix("_met")

func _one(id: String, lines: Array) -> String:
	var turn: int = _turn.get(id,randi()%lines.size());_turn[id] = turn+1
	return str(lines[turn%lines.size()])

## `guess` is what the ears think of when they are not sure.
func reply(text: String, player: Node, guess: String = "") -> Dictionary:
	var progress := player.get_node("SurvivalProgression");var director := player.get_node_or_null("RobotDirector")
	var out := {"id":"","lines":[],"follow":"","note":"","end":false}
	if text.strip_edges().is_empty(): out.lines = [DEAF];return out
	var id := find(text,progress)
	if not _asked.is_empty():
		var open := _asked;_asked = ""
		if id in ["yes","okay"]: text = open;id = find(open,progress);out.agreed = true
		elif id=="no": out.lines = [ONCE_MORE];out.id = "no";return out
	if id.is_empty() and not guess.is_empty():
		_asked = guess;out.id = "meant";out.lines = [_one("meant",MEANT)];out.note = guess.to_upper()+"?";return out
	var topic: Dictionary = TOPICS.get(id,{})
	var kind := str(topic.get("kind",""))
	out.id = id;out.end = bool(topic.get("end",false))
	match kind:
		"next":
			var body := _body()
			if body!="good": out.lines.append(BODY[body])
			out.lines.append(NOW.get(str(progress.CHAPTERS[int(progress.level)-1][0]),NOW["MAKE CAMP"]))
			var told: Dictionary = player.get_node("StoryMissions").guide()
			out.note = str(told.get("step",""));out.follow = "story"
			if told.get("where") is Vector3: out.lines.append_array(_way(player,told.where))
		"where":
			var isle := _isle(player)
			if player.get("is_swimming")==true and player.global_position.y<-1.5: out.lines = [BELOW]
			elif isle!=null and HERE.has(str(isle.get_meta("map_label",""))): out.lines = [HERE[str(isle.get_meta("map_label",""))]]
			else: out.lines = [_one("sea",AT_SEA)]
		"state":
			out.lines = [BODY[_body()]];out.note = "Health %d · Food %d · Water %d"%[Stats.health,Stats.hunger,Stats.thirst]
		"time":
			var hour := fposmod(_hour(player),24.0)
			out.lines = [HOURS[3 if hour<5.0 or hour>=20.0 else 0 if hour<11.0 else 1 if hour<16.5 else 2]]
			out.note = "Day %d · %02d:%02d"%[int(player.call("get_survival_day")),int(hour),int(fmod(hour,1.0)*60.0)]
		"weather":
			var rain := player.get_node_or_null("RainSystem")
			out.lines = [SKY[1 if rain!=null and float(rain.get("_intensity"))>.15 else 0]]
		"danger":
			out.lines = [ALARM[_threat(player,director)]] if not _threat(player,director).is_empty() else [CALM]
		"missing":
			out.lines = [LISTED];out.note = str(load("res://scripts/nova_advice.gd").missing(player).text)
		"this":
			var advice: GDScript = load("res://scripts/nova_advice.gd")
			var seen: Dictionary = advice.food(player) if "eat" in text.to_lower() or "drink" in text.to_lower() else advice.what(player)
			out.lines = [seen.line];out.note = str(seen.title)+" · "+str(seen.text)
		"again": out.lines = said.duplicate() if not said.is_empty() else [_one("lost",LOST)]
		"more":
			var more: Dictionary = TOPICS.get(last,{})
			if last!="why" and more.get("say",[]).size()>1: out.id = last;out.lines = [_one(last,more.say)]
			elif last=="next": out.id = "why_here";out.lines = [_one("why_here",TOPICS["why_here_truth" if _open(TOPICS.why_here_truth,progress) else "why_here"].say)]
			else: out.lines = [_one(id,topic.say)]
		_:
			if id.is_empty(): out.lines = [LOST[_lost%LOST.size()]];_lost += 1
			else: out.lines = [_one(id,topic.say)]
	if kind=="make" or id in ["metal","wood","weapon","boat"]:
		var item := _item(text)
		if not item.is_empty():
			out.lines = [RECIPE];var cost: Dictionary = Inventory.craft_cost(item) if Inventory.ITEM_RECIPES.has(item) else Inventory.recipe_cost(item)
			var parts := PackedStringArray()
			for part in cost: parts.append("%s %d/%d"%[part,mini(Inventory.total(part),int(cost[part])),int(cost[part])])
			out.note = item.capitalize()+" · "+", ".join(parts)
	if topic.has("isle"):
		var spot := _place(player,str(topic.isle))
		if spot!=null and spot!=_isle(player): out.lines.append_array(_way(player,spot.global_position))
	if kind!="again": last = out.id;said = out.lines.duplicate()
	return out

func _body() -> String:
	if Stats.health<35.0: return "health"
	if Stats.thirst<25.0: return "thirst"
	return "hunger" if Stats.hunger<25.0 else "good"

func _way(player: Node, at: Vector3) -> Array:
	var to: Vector3 = at-player.global_position;to.y = 0.0
	var ahead: Vector3 = -(player.camera as Camera3D).global_basis.z;ahead.y = 0.0
	if to.length()<3.0 or ahead.length()<.01: return []
	var turn := ahead.signed_angle_to(to,Vector3.UP);var side := "ahead" if absf(turn)<PI*.22 else "behind" if absf(turn)>PI*.72 else "left" if turn>0.0 else "right"
	var far := to.length()
	return [WAY[side],FAR[0 if far<15.0 else 1 if far<70.0 else 2 if far<220.0 else 3]]

func _place(player: Node, label: String) -> Node3D:
	if label=="raft": return player.get_tree().get_first_node_in_group("raft")
	for island in player.get_tree().get_nodes_in_group("island"):
		if str(island.get_meta("map_label",""))==label: return island
	return null

func _isle(player: Node) -> Node3D:
	var best: Node3D = null;var near_ := 95.0
	for island in player.get_tree().get_nodes_in_group("island"):
		var away: float = Vector2(island.global_position.x-player.global_position.x,island.global_position.z-player.global_position.z).length()
		if away<near_: near_ = away;best = island
	return best

func _hour(player: Node) -> float:
	var clock := player.get_tree().current_scene.find_child("TimeOfDay",true,false)
	return float(clock.get("current_time")) if clock!=null and clock.get("current_time")!=null else 12.0

func _threat(player: Node, director: Node) -> String:
	if director!=null:
		for robot in director.robots():
			if robot.global_position.distance_to(player.global_position)<90.0: return "robot"
	for shark in player.get_tree().get_nodes_in_group("shark"):
		if shark.visible and shark.global_position.distance_to(player.global_position)<60.0: return "shark"
	return ""

## The craftable thing named in the sentence, longest name first.
static func _item(text: String) -> String:
	var words := tidy(text);var best := "";var top := 0.0
	for list in [Inventory.ITEM_RECIPES,Inventory.RECIPES]:
		for item in list:
			var need := tidy(str(item).capitalize());var sum := 0.0
			for word in need:
				var one := 0.0
				for heard in words: one = maxf(one,near(heard,word))
				if one<=0.0: sum = 0.0;break
				sum += one*word.length()
			if sum>top: top = sum;best = str(item)
	return best
