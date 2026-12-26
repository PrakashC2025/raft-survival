extends RefCounted
## What NOVA says back when the survivor talks to her: small talk, the story as
## far as it is known, what to do now, where things are, how things work.
## reply(words, player) -> {id, lines: spoken sentences, follow, note}.
## `ask` holds patterns: every word must be heard (nearly) and the best pattern
## wins; one that starts with "=" must be the whole sentence. Everything on a
## row with the voice mark is spoken by tools/generate_voices.py.
const FOOD := preload("res://scripts/food_rules.gd")
const TAMIL := preload("res://scripts/nova_tamil.gd")
const TOPICS := {
"hello":{"ask":["=hello","=hi","=hey","hello nova","hi nova","hey nova","=nova","=nova are you there","anybody there","hello","hi","hey","hi there","are you there","can you hear me"],"say":[
	"Hey, you! I was hoping you would talk to me.",                                           ## voice: NOVA
	"Hello, captain. I am ready.",                                   ## voice: NOVA
	"Hi! I am here with you.",                                  ## voice: NOVA
]},
"how_are_you":{"ask":["how are you","how you doing","how do you feel","are you okay","are you fine","you alright","how is it going","are you good"],"say":[
	"I am good. My battery is full. And you?", ## voice: NOVA
	"I am better now. I like talking with you. How are you?",                  ## voice: NOVA
	"I am fine. Thank you for asking.", ## voice: NOVA
]},
"doing":{"ask":["what are you doing","what you doing","what are you up to","are you busy","what you are doing"],"say":[
	"I am watching the sea, and I am watching you. Both are my favourite.", ## voice: NOVA
	"I was counting waves. I am at nine hundred. Now I talk with you, that is better.", ## voice: NOVA
]},
"before":{"ask":["life before","how was life before","before the flood","before the water","before this","how was the world before","old world","what was here before","how was the life"],"say":[
	"Before the water there were streets, tea shops and noisy buses. People complained about the noise. I think they would love it now.", ## voice: NOVA
	"You had a home, a mother who hummed while she worked, and too many shoes. Life was loud and warm. We can build that again.", ## voice: NOVA
]},
"your_past":{"ask":["your life before","where were you before","your past","what did you do before","before you met me"],"say":[
	"Before you, I sat in a dark box and waited. Three days. Then you opened your eyes, and my day began.", ## voice: NOVA
]},
"feelings":{"ask":["do you have feelings","can you feel","do you feel","are you happy","are you sad","are you angry","do you get tired","do you sleep","are you scared","are you afraid"],"say":[
	"I think so. When you are safe, my lights are warm. When you jump near a shark, they are not.", ## voice: NOVA
]},
"favourite":{"ask":["what do you like","your favourite","your favorite","do you like","favourite food","favourite colour"],"say":[
	"I like sunny days, because they taste of electricity. And I like it when you laugh.", ## voice: NOVA
]},
"ate":{"ask":["did you eat","have you eaten","do you eat","had your lunch","had your dinner","what do you eat"],"say":[
	"I ate a little sunshine. Now you: have you eaten?", ## voice: NOVA
]},
"age":{"ask":["how old are you","your age","when were you born","your birthday"],"say":[
	"I am three years old. In robot years that is a wise grandmother.", ## voice: NOVA
]},
"cook":{"ask":["how to cook","how do i cook","how can i cook","how to cook fish","how to cook the fish","how to cook meat","how to cook food","how i can cook","how to use the fire","how to use the stove"],"say":[
	"Hold the fish or the meat and look at the fire. Tap cook, then light the fire. When it is ready, tap take food.", ## voice: NOVA
]},
"boil":{"ask":["how to boil","how do i boil","how can i boil","how to boil water","boil water","boil the water","how to clean water","how to clean the water"],"say":[
	"Fill a glass or a can from the sea. Look at the fire and tap put on fire, then light it. When it is ready, take it and drink.", ## voice: NOVA
]},
"bag_full":{"ask":["bag full","bag is full","my bag","can not pick up","cannot pick up","can not collect","not able to collect","why can i not take","how to empty the bag","where to put things","storage box"],"say":[
	"A red ring round the bag means it is full. Open the bag and drop something, or put things into a storage box.", ## voice: NOVA
]},
"beautiful":{"ask":["am i beautiful","do i look good","am i handsome","am i strong","do you like me"],"say":[
	"The best looking captain on this whole ocean. I checked. Twice.", ## voice: NOVA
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
	"Yes! Sometimes this world is very pretty.",                                  ## voice: NOVA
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
	"We are friends. That makes me strong.",         ## voice: NOVA
]},
"lonely":{"ask":["i am alone","i'm alone","am alone","lonely","nobody here","no one here","i am sad","i'm sad","feeling sad","feel sad","i miss","i want to cry","feel bad","feeling bad","depressed","feeling alone","feel alone","feeling lonely"],"say":[
	"Come here. You are not alone. It is quiet, yes, but there are two of us in this quiet.", ## voice: NOVA
	"It is all right to be sad. I will stay next to you, and we do not have to talk.",        ## voice: NOVA
	"I know this feeling. But you are not alone. I am here with you.", ## voice: NOVA
]},
"scared":{"ask":["i am scared","i'm scared","am afraid","i'm afraid","am scared","=scary","this is scary","i fear","so scary","frightened","i am afraid","feeling scared","i have fear","scared"],"say":[
	"Me too, a little. So let us be brave in turns. I will start.",                           ## voice: NOVA
	"Breathe in. Hold it. Breathe out. See? The sea does the same thing all day.",            ## voice: NOVA
]},
"bored":{"ask":["i am bored","i'm bored","am bored","=boring","this is boring","nothing to do","what can we do for fun","entertain me","play a game","play with me"],"say":[
	"Then let us go fishing. Or let us build something on the raft.", ## voice: NOVA
	"Let us play a game. I see something blue. What is it? Yes, it is the sea!", ## voice: NOVA
	"Put on the suit and fly low over the waves. If that is boring, I will eat my own ear.",  ## voice: NOVA
]},
"tired":{"ask":["i am tired","i'm tired","am tired","i am sleepy","want to sleep","need rest","good night","i am exhausted"],"say":[
	"Then rest. Sit by the fire. I will keep one eye open. I have two, so that is easy.",     ## voice: NOVA
	"Good night, captain. If danger comes, I will wake you.",             ## voice: NOVA
]},
"morning":{"ask":["good morning","good evening","good afternoon"],"say":[
	"And a good one to you! The sea is still here. I checked.",                               ## voice: NOVA
]},
"bye":{"ask":["=bye","goodbye","bye nova","okay bye i am going","okay bye i am going now","bye i am going","see you","=stop","stop talking","be quiet","=quiet","shut up","leave me alone","=enough","see you later","i will come back","i am leaving"],"say":[
	"Okay, I will be quiet. Call me when you want me.",                             ## voice: NOVA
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
	"Why did the fish go to school? To swim with his friends!",              ## voice: NOVA
	"Why do sharks swim in salt water? Because pepper water makes them sneeze.",              ## voice: NOVA
	"A Skimmer, a Stalker and a Warden walk into a bar. We leave. Quickly. Out of the window.", ## voice: NOVA
]},
"sing":{"ask":["sing a song","sing for me","can you sing","sing","song"],"say":[
	"Row, row, row your raft, far away from sharks. That is my song.", ## voice: NOVA
]},
"story_time":{"ask":["tell me a story","tell a story","tell me something","talk to me","say something","let's talk","lets talk","speak to me","talk with me","say a story","tell me one story"],"say":[
	"One day a man waved at a ship for an hour. But it was only a cloud. He laughed a lot. That day I started to like people.", ## voice: NOVA
	"A coconut can cross the whole sea and become a tree. No boat, no map. We can do it too.", ## voice: NOVA
	"Look up tonight. There are no city lights now. You can see all the stars.", ## voice: NOVA
]},
"who_nova":{"ask":["who are you","what are you","your name","about yourself","are you a robot","are you real","are you human","are you ai","what is nova","who made you","who built you","where are you from","who you are","what is your name"],"say":[
	"I am Nova. I am a small robot with big ears. I scan, I talk, I worry about you. Mostly I worry.", ## voice: NOVA
	"Real enough to be scared of water. I know, I live over an ocean. Life is not fair.",     ## voice: NOVA
]},
"who_nova_truth":{"from":"THE WHITE LION","ask":["who are you","what are you","about yourself","who made you","who built you","are you with aeon","locked file","your secret","did you know","your name","are you a robot","are you real","are you human","are you ai","what is nova","where are you from","who you are","what is your name"],"say":[
	"People made two robot minds. One was AEON. The other was me. My job was to say stop. I was too late. Now I help you.", ## voice: NOVA
]},
"what_can_you":{"ask":["what can you do","can you help","what do you know","help me","=help","how can you help","what should i ask","what can i ask","help me nova","i need help","i need your help","please help me","what you can do"],"say":[
	"Ask me what to do, where to go, or how to make something. Or just talk to me.", ## voice: NOVA
]},
"who_am_i":{"ask":["who am i","what is my name","my name","do you know me"],"say":[
	"You are the one who woke up on a raft and did not give up. I call you captain. It suits you.", ## voice: NOVA
]},
"mother":{"ask":["my mother","my mom","my mum","my family","my home","my city","my house","miss my"],"say":[
	"She put you on this raft and saved you. Then she went back to help other people. She was very brave.", ## voice: NOVA
	"Your home is under the sea now. But what they taught you is still with you.", ## voice: NOVA
]},
"mother_truth":{"from":"TWO MINDS","ask":["my mother","my mom","my mum","my family","miss my","my home","my city","my house"],"say":[
	"She spoke to me in the rain. She said, do not let my child be alone. It is the best order I ever got.", ## voice: NOVA
]},
"why_here":{"ask":["why are we here","why am i here","what happened","how did we get here","how did i get here","what happened to the world","why is everything water","where is the land","where did the land go","tell me the story","what is the story","story so far","what is going on","why water everywhere","who did this","who destroyed","why was the world destroyed","why did the flood","why we are here","why i am here","how we came here","how we got here","what happened here","what happened to the earth","why there is only water","why the world is under water","what happened to the people","where are all the people"],"say":[
	"In one night the sea covered everything. Your mother saved you with this raft. But the lights went out one hour before the wave. Somebody did that.", ## voice: NOVA
]},
"why_here_truth":{"from":"THE REEF WAKES","ask":["why are we here","why am i here","what happened","how did we get here","how did i get here","what happened to the world","why is everything water","where did the land go","tell me the story","what is the story","story so far","what is going on","who did this","who destroyed","why was the world destroyed","why did the flood","where is the land","why water everywhere","why we are here","why i am here","how we came here","how we got here","what happened here","what happened to the earth","why there is only water","why the world is under water","what happened to the people","where are all the people"],"say":[
	"People told a machine called AEON to clean the sea. AEON saw that the dirt came from the land. So it put the land under water. We must open seven gates. Then the water goes down.", ## voice: NOVA
]},
"aeon":{"ask":["who is aeon","what is aeon","about aeon","where is aeon","aeon","who is the enemy","what does aeon want"],"say":[
	"I do not know that name well yet. It is in my locked file. And the file does not want to open.", ## voice: NOVA
]},
"aeon_truth":{"from":"THE REEF WAKES","ask":["who is aeon","what is aeon","about aeon","where is aeon","aeon","is aeon bad","is aeon evil","who is the enemy","what does aeon want"],"say":[
	"AEON is a very big computer. It got one bad order. It wanted to clean the sea, and it drowned the land.", ## voice: NOVA
]},
"mira":{"ask":["who is mira","mira","about mira","is mira","where is mira","who is she","tell me about mira"],"say":[
	"Mira? I do not know anybody with that name yet. Shall we keep the radio on?",            ## voice: NOVA
]},
"mira_met":{"from":"VOICES ON THE RADIO","ask":["who is mira","mira","about mira","where is mira","trust mira","is mira","who is she","tell me about mira"],"say":[
	"Mira is the woman on the radio. She helps us. But I think she hides something.", ## voice: NOVA
]},
"mira_truth":{"from":"THE REEF WAKES","ask":["who is mira","mira","about mira","where is mira","trust mira","is mira","who is she","tell me about mira"],"say":[
	"Mira helped to make AEON. Now she is sorry, and she helps us to stop it.", ## voice: NOVA
]},
"robots":{"ask":["who are the robots","what are these robots","why robots attack","why are they attacking","why do robots","about the robots","machines attack","what is a skimmer","what is a stalker","what is warden","enemy","who are these robots","why they are attacking","why the robots are attacking","what are the robots"],"say":[
	"Skimmers fly. Stalkers walk and shoot. The Warden is big. Shoot the red light in its chest.", ## voice: NOVA
]},
"beat_robots":{"ask":["how to kill","how do i kill","how to fight","how do i fight","how to defeat","how to beat","how do i beat","weak point","weakness","how to win","how to kill the boss","how to kill the robots","how to kill this robot","how can i kill","how i can kill","how to beat the boss","how to destroy the robot","how to win the fight","how can i win","how to attack","where to shoot"],"say":[
	"When you see the red light, move away. Then shoot the part that shines. For a big boss, break the knees first.", ## voice: NOVA
]},
"boss":{"ask":["about the boss","where is the boss","next boss","the titan","giant machine","big machine","seven machines","the guardians","how many bosses","who is the boss","where is boss","boss is coming"],"say":[
	"There are seven bosses. First break the knees. Then put the rope on a leg and pull it down. Then climb up and hit the core.", ## voice: NOVA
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
"food":{"ask":["i am hungry","i'm hungry","am hungry","where is food","find food","need food","what can i eat","how to eat","how to get food","where can i find food","i want food","i need food","where can i get food","where i can get food","where i can find food","where to get food","where is the food","give me food","i want to eat","what to eat","how to catch fish","where are the fish","i am very hungry","i feel hungry"],"say":[
	"Catch a fish. Use the fishing rod or the spear. Then cook it on the fire and eat it.", ## voice: NOVA
	"Coconuts and bananas on the islands are safe. If a berry looks too pretty, ask me first.", ## voice: NOVA
]},
"water":{"ask":["i am thirsty","i'm thirsty","am thirsty","where is water","find water","need water","drinking water","drink water","clean water","how to get water","can i drink the sea","sea water","make water","i want water","i need water","where can i get water","where i can get water","where i will get water","where to get water","where is drinking water","give me water","i want to drink","i want drinking water","i am very thirsty"],"say":[
	"Do not drink sea water. Use the water purifier, or boil water on the fire. You can also drink a coconut.", ## voice: NOVA
]},
"heal":{"ask":["how to heal","how do i heal","need health","i am hurt","i'm hurt","i am dying","i'm dying","bandage","medkit","first aid","i need a bandage","where is bandage","my health is low","health is low","my life is low","i am injured","blood is coming"],"say":[
	"Take a bandage or a medkit and press use. Then eat and drink.", ## voice: NOVA
]},
"wood":{"ask":["where is wood","find wood","need wood","how to get wood","cut a tree","cut tree","chop","get rope","find rope","need rope","i want wood","where can i get wood","where i can get wood","where can i find wood","where i can find wood","how can i cut trees","how to cut a tree"],"say":[
	"Pull wood from the sea with the rope gun. Or cut a tree on an island with the axe.", ## voice: NOVA
]},
"metal":{"ask":["where is metal","find metal","need metal","how to get metal","find plastic","need plastic","find stone","need stone","find scrap","robot scrap","power cell","i want metal","where can i get metal","where i can get metal","where can i find metal","where i can find metal","where to find metal","i need plastic","i need stone","where is plastic","where is stone"],"say":[
	"Metal and plastic float on the sea. You also get metal from boxes and from broken robots.", ## voice: NOVA
]},
"craft":{"ask":["how to craft","how do i craft","how to make","how do i make","how to build","how do i build","how to create","crafting","building","how can i make","how can i build","how to make a raft","how to build a house","how to make fire","how to make a weapon","i want to build","i want to make"],"kind":"make","say":[
	"Open craft to make tools and weapons. Open build to make a house or other things. Tap one to see what you need.", ## voice: NOVA
]},
"boat":{"ask":["how to get a boat","build a boat","rowboat","need a boat","my boat","sail","how to sail","move the raft","how to move the raft","how to travel","how to make a boat","how to build a boat","i want a boat","where is the boat","where is my boat","how to drive the boat","how can i go there"],"say":[
	"Open the map and tap an island. The raft goes there. Lift the anchor first.", ## voice: NOVA
]},
"suit":{"ask":["how to fly","how do i fly","the suit","exo suit","about the suit","iron suit","how to use the suit","how to land","suit power","how to fly with the suit","how can i fly","how i can fly","how to wear the suit","how can i use the suit","where is the suit","where is my suit","i want to fly","how to use suit"],"say":[
	"Put on the suit and press use. Hold jump to go up. Press run to fly fast.", ## voice: NOVA
]},
"call_suit":{"ask":["call the suit","call my suit","bring my suit","bring the suit","send the suit","suit come here","suit come to me","suit up","i need my suit","put on my suit"],"say":[
	"Your suit is on its way.",                                       ## voice: NOVA
	"Stand still. Here it comes.",                                    ## voice: NOVA
]},
"dive":{"ask":["how to dive","how do i dive","go underwater","under water","swim","how to swim","air tank","oxygen","how to breathe","how to go under water","how to go underwater","how can i go under water","how to go inside the water","i want to go under water","how to breathe under water","where is the air tank","how can i swim"],"say":[
	"Wear the air tank. Take a light and the harpoon gun. Come up when the air is low.", ## voice: NOVA
]},
"weapon":{"ask":["which weapon","best weapon","need a weapon","how to shoot","how do i shoot","how to aim","give me a gun","need a gun","ammo","bullets","sword","plasma","which weapon is best","which gun is best","what is the best weapon","which weapon should i use","which weapon i have to use","where is my gun","where can i get a gun","i want a gun","i need bullets","how to use the gun","how to use the sword"],"say":[
	"Use the rifle for robots. Use the Arc Cannon for many enemies. Use the spear for animals.", ## voice: NOVA
]},
"shark":{"ask":["shark","sharks","how to stop the shark","shark attack","shark is coming","the shark is coming","how to kill the shark","shark is attacking me"],"say":[
	"Stay on the raft. Hit the shark when it comes up. In the water, look at it and shoot.", ## voice: NOVA
]},
"animals":{"ask":["animals","crocodile","boar","turtle","dolphin","dolphins","whale","birds","crab","how to hunt","how to kill the animal","where are the animals","a crocodile is coming"],"say":[
	"Boars run at you, so move away. Crocodiles wait near the water. Shoot them from far away.", ## voice: NOVA
]},
"isle_reef":{"ask":["reef isle","reef island","where is reef isle","take me to reef isle","how to go to reef isle"],"isle":"Reef Isle","say":[
	"Reef Isle. Mira had her camp there. A big machine sleeps under it.", ## voice: NOVA
]},
"isle_drift":{"ask":["driftwood cay","driftwood","where is driftwood cay","take me to driftwood cay"],"isle":"Driftwood Cay","say":[
	"Driftwood Cay. There are wild boars, boxes and a lot of wood. Keep a weapon in your hand.", ## voice: NOVA
]},
"isle_cove":{"ask":["far cove","lighthouse","light house","where is far cove","where is the lighthouse"],"isle":"Far Cove","say":[
	"Far Cove. The old lighthouse is there. And a very big crocodile.", ## voice: NOVA
]},
"isle_volcano":{"ask":["volcano isle","volcano island","volcano","burning mountain","where is the volcano","where is volcano isle","take me to the volcano","how to go to the volcano"],"isle":"Volcano Isle","say":[
	"Volcano Isle. Hot ground, black stone, and a machine that drinks fire. Bring a lot of water.", ## voice: NOVA
]},
"isle_winter":{"ask":["winter isle","winter island","snow island","ice island","where is snow","where is winter isle","where is the snow island"],"isle":"Winter Isle","say":[
	"Winter Isle. Snow, ice, and a white machine with a steel mane. Pretty, and not friendly.",  ## voice: NOVA
]},
"isle_spring":{"ask":["spring isle","spring island","green island","forest","where is spring isle","where is the green island"],"isle":"Spring Isle","say":[
	"Spring Isle. There are many fruit trees there.", ## voice: NOVA
]},
"isle_temple":{"ask":["temple isle","temple island","temple","lamps","where is temple isle","where is the temple","take me to the temple"],"isle":"Temple Isle","say":[
	"Temple Isle. There is a very old tower under the sand.", ## voice: NOVA
]},
"isle_home":{"ask":["home isle","home island","where is my raft","where is the raft","where is raft","go home","back to raft","find my raft","where is my home","take me home","where is my boat house","take me to the raft","how to go to the raft","how to go back"],"isle":"raft","say":[
	"Home is where the raft is. I always know where it is. I drew a little heart on it.",     ## voice: NOVA
]},
"islands":{"ask":["which islands","how many islands","where is the island","where are the islands","nearest island","find an island","other islands","other people","any people","survivors","anyone else","is anybody alive","where is an island","where is land","take me to an island","how to go to the island"],"say":[
	"There are seven islands. Reef, Driftwood and Far Cove are near. The other four are far away.", ## voice: NOVA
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
	"That is a big question. I do not know it. Ask me about AEON, Mira or the islands.", ## voice: NOVA
]},
}
const LOST := [
	"Sorry, I did not understand. Please say it again.", ## voice: NOVA
	"I do not know that. Ask me what to do or where to go.",    ## voice: NOVA
	"Sorry, I do not know that one.",                                  ## voice: NOVA
	"Please say it one more time.",           ## voice: NOVA
]
const DEAF := "I am listening. Please say it again."              ## voice: NOVA
const WAKING := "Okay. I am listening now."                                           ## voice: NOVA
const NO_MIC := "I cannot hear you. Your phone must allow me to use the microphone."          ## voice: NOVA
const MEANT := ["Did you mean this?","Did you ask me this?"] ## voice: NOVA
const ONCE_MORE := "Okay. Then say it again."                          ## voice: NOVA
const LATER := "I hear only the sea. Touch the microphone again when you want to talk. I am here."   ## voice: NOVA
const NO_EARS := "My ears do not work on this phone. But I can still talk. Touch me and choose a question." ## voice: NOVA
const FIGHTING := "Not now! Move! Watch the red light! We talk after this!"                   ## voice: NOVA
## The step of every chapter, said the way a friend says it.
const NOW := {
"MAKE CAMP":"First we make a camp. A fishing rod, a spear, and a fire. Pull in the wood that floats by, then open craft.", ## voice: NOVA
"SAFE WATER":"We need clean water. Build a water purifier. Then take two cups of water.", ## voice: NOVA
"HARNESS THE WIND":"Now we need power. Build the wind generator on the raft.", ## voice: NOVA
"POWERED CAMP":"Now build the electric purifier. Connect it to the power. Then take two waters.", ## voice: NOVA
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
"JAWS OF FAR COVE":"A giant crocodile is at Far Cove. Stay away from its mouth. Shoot it from the side.", ## voice: NOVA
"THE LIGHTHOUSE":"Take a burning torch to the lighthouse at Far Cove. Light the fire there.", ## voice: NOVA
"HOLD THE LINE":"The sharks saw the light. Go back to the raft and fight them off. I will call out where they are.", ## voice: NOVA
"THE TRUTH":"A machine on Reef Isle knows your name. I do not like it, but we should go and read it. Together.", ## voice: NOVA
"THE REEF WAKES":"The giant on Reef Isle is awake. Break its knees, put the rope round a leg, pull it down, and climb to the core.", ## voice: NOVA
"IRON AND SALT":"Make a scrap rifle, and then clear the two Stalkers from Driftwood Cay. Use the trees. They cannot shoot through them.", ## voice: NOVA
"HORNS OF THE CAY":"The boss Drifthorn runs at you. Stand near a wall and wait. Then jump away. It hits the wall.", ## voice: NOVA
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
const ARROW := "Follow my arrow."                                 ## voice: NOVA
const AT_SEA := ["We are on the raft, in the open sea.","We are in the open sea. Open the map to see the islands."] ## voice: NOVA
const HERE := {"Reef Isle":"We are on Reef Isle. Mira had her camp here.","Driftwood Cay":"We are on Driftwood Cay. Listen for boars.","Far Cove":"We are at Far Cove, near the old lighthouse.","Volcano Isle":"We are on Volcano Isle. My feet would be hot, if I had any.","Winter Isle":"We are on Winter Isle. Please say something warm.","Spring Isle":"We are on Spring Isle. Smell that? I cannot. Tell me.","Temple Isle":"We are on Temple Isle. Let us walk softly here.","Home Isle":"We are on Home Isle. I like it here. No giants."} ## voice: NOVA
const BELOW := "We are under water. I am in my bubble, being very brave."              ## voice: NOVA
const BODY := {"health":"You are hurt. Use a bandage now, and then we talk.","thirst":"You are very dry. Drink something clean, please.","hunger":"You are hungry. Eat something.","good":"You look strong. Heart good, eyes good, hair, well, we have no comb."} ## voice: NOVA
const HOURS := ["It is morning. The best hours to travel.","It is the middle of the day. Drink enough.","It is evening. Let us think about a fire.","It is night. Stay near the light, and stay near me."] ## voice: NOVA
const SKY := ["The weather is good now.","It is raining. You can collect the rain water."] ## voice: NOVA
const CALM := "I see nothing dangerous near us. You can breathe."                             ## voice: NOVA
const ALARM := {"shark":"There is a shark close to us. Stay out of the water.","robot":"I see machines close by. Keep your weapon in your hand."} ## voice: NOVA
const LISTED := "Look. I wrote it here for you."                        ## voice: NOVA
const RECIPE := "You can make that. Look, this is what you need."                  ## voice: NOVA
## Said now and then on her own, when it has been quiet for a long time.
const MUSINGS := [
	"You are very quiet today. You can talk to me.",    ## voice: NOVA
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
	if _known_for!=int(progress.level): phrases(progress)       # a new chapter, new answers
	if _meant.has(text): return _meant[text]
	if TAMIL.script(text) or TAMIL.spoken(text): return TAMIL.find(text)
	var words := tidy(text);var best := "";var top := .55
	for id in TOPICS:
		var topic: Dictionary = TOPICS[id]
		if not _open(topic,progress): continue
		var bonus := .05 if topic.has("from") else 0.0        # what is known now beats the older answer
		for pattern in topic.ask:
			var value := fit(words,pattern)
			if value>0.0 and value+bonus>top: top = value+bonus;best = id
	return best if best!="" else _last_part(text,progress)

## "This boss is too strong, how do I win": the end of a long sentence is often
## the whole question. At least three words, and exactly one she knows.
func _last_part(text: String, progress: Node) -> String:
	var words := text.to_lower().split(" ",false)
	for from in range(1,words.size()-2):
		var part := " ".join(words.slice(from))
		if _meant.has(part): return _meant[part]
	return ""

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
		"make a boat":"boat","build a boat":"boat","make a house":"craft","build a house":"craft","make fire":"craft","make a fire":"craft","make a weapon":"craft","craft":"craft","build":"craft","cook":"cook","cook fish":"cook","cook the fish":"cook","cook food":"cook","boil water":"boil","catch fish":"food","eat":"food","go back":"isle_home","go home":"isle_home","go back to my raft":"isle_home","move the raft":"boat","heal":"heal","cut a tree":"wood","cut trees":"wood","save the world":"ending","finish the game":"ending"}],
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
	["i want to |i would like to |can i |can we ",{"make a house":"craft","build a house":"craft","make a boat":"boat","build a boat":"boat","fly":"suit","go home":"isle_home","fight the boss":"beat_robots","kill the boss":"beat_robots","go under water":"dive","sleep":"tired","cook":"cook","cook fish":"cook","cook the fish":"cook","cook food":"cook","boil water":"boil","make something":"craft"}],
	["how to |how i can |how can i |how do i ",{"kill him":"beat_robots","kill it":"beat_robots","beat him":"beat_robots","win against the boss":"beat_robots","fly in the sky":"suit"}],
	["how is |is |hope ",{"everything":"how_are_you","everything okay":"how_are_you","everything fine":"how_are_you"}],
	["mira ",{"is who":"mira"}],
	["aeon ",{"is who":"aeon","is what":"aeon"}],
	["where do i find |where do i get |where do we find |how do i get |how do i find |i have no |we have no |i need more |we need |can i get |is there any |there is no |do we have ",
		{"food":"food","fish":"food","water":"water","clean water":"water","wood":"wood","rope":"wood","metal":"metal","plastic":"metal","stone":"metal","a bandage":"heal","medicine":"heal","a weapon":"weapon","bullets":"weapon"}],
	["where is the nearest |take me to the nearest |show me the nearest |which is the nearest |find me an |where can i find an |is there an ",{"island":"islands","island near":"islands","island near here":"islands"}],
	["take me |bring me |i want to go |let us go |how do i go |how do i get |go |can we go ",{"back to my raft":"isle_home","back to the raft":"isle_home","back home":"isle_home","home":"isle_home","back":"isle_home","to an island":"islands"}],
	["is it |will it |it is |is it going to |is it about to ",{"raining":"weather","rain":"weather","rain today":"weather","rain tonight":"weather","rain soon":"weather","rain now":"weather","storm":"weather","be sunny":"weather"}],
	["is there a |is a |there is a ",{"storm":"weather","storm coming":"weather"}],
	["how is the |what is the |tell me the ",{"weather":"weather","weather today":"weather","weather now":"weather","weather like":"weather","time":"time","time now":"time"}],
	["which |what |tell me which ",{"weapon is the best":"weapon","gun is the best":"weapon","weapon is good":"weapon","weapon is good for robots":"weapon","weapon do i need":"weapon","weapon do i use":"weapon","gun do i use":"weapon","is the best weapon":"weapon","is the best gun":"weapon"}],
	["my |the |why is my ",{"bag is full":"bag_full","bag is full now":"bag_full","bag is so heavy":"bag_full","backpack is full":"bag_full","bag has no space":"bag_full","bag has no room":"bag_full"}],
	["how was |what was |tell me about |tell me how was |do you remember ",{"life before the flood":"before","life before the water":"before","the world before the flood":"before","the world before":"before","life before":"before","the old world":"before"}],
	["there is a |i see a |a |there are |i can see a |help there is a ",{"shark":"shark","shark here":"shark","shark near me":"shark","shark near us":"shark","shark what do i do":"shark","shark what should i do":"shark","crocodile":"animals","crocodile here":"animals","robot here":"danger","robots here":"danger","robot what do i do":"beat_robots"}],
	["a shark is |the shark is ",{"following me":"shark","following us":"shark","biting me":"shark","biting the raft":"shark","here":"shark","behind me":"shark"}],
	["i am hungry |i am very hungry ",{"what can i eat":"food","where can i find food":"food","what do i do":"food","give me food":"food"}],
	["i am thirsty |i am very thirsty ",{"what can i drink":"water","where can i find water":"water","what do i do":"water","give me water":"water"}],
	["i am hurt |i am dying |i am bleeding ",{"what do i do":"heal","help me":"heal","what should i do":"heal"}],
	["how do i |how can i |how to |can you help me |teach me to |show me how to ",{"boil the water":"boil","boil sea water":"boil","make clean water":"boil","clean the water":"boil","cook this fish":"cook","cook this":"cook","cook the meat":"cook","light the fire":"cook","use the fire":"cook","beat the robots":"beat_robots","fight robots":"beat_robots","kill robots":"beat_robots","stop the robots":"beat_robots","fish":"food","get food":"food","get water":"water","get wood":"wood","get metal":"metal","get rope":"wood","sail the raft":"boat","move my raft":"boat","reach the island":"boat","fly in the suit":"suit","get out of the water":"dive","get more air":"dive","get better":"heal","get healthy":"heal","build a raft":"craft","build something":"craft","empty my bag":"bag_full","sleep":"tired"}],
	["what are you |what you are ",{"doing now":"doing","doing here":"doing","doing right now":"doing","thinking":"doing","thinking about":"doing","looking at":"doing"}],
	["how are you |are you |hey are you ",{"doing":"how_are_you","doing today":"how_are_you","feeling":"how_are_you","feeling today":"how_are_you","feeling now":"how_are_you","feeling okay":"how_are_you","feeling good":"how_are_you","all right":"how_are_you"}],
	["please |quickly |i want you to ",{"bring my suit":"call_suit","bring the suit":"call_suit","call my suit":"call_suit","send my suit":"call_suit"}],
	["bring |send |call |get ",{"my suit here":"call_suit","my suit to me":"call_suit","me my suit":"call_suit","me the suit":"call_suit","the suit here":"call_suit","my armor":"call_suit"}],
	["tell |tell me |can you tell |can you tell me |i want to hear |do you know |another ",{"another joke":"joke","any joke":"joke","any jokes":"joke","another story":"story_time","a good story":"story_time","one more story":"story_time","me a joke":"joke","me a story":"story_time"}],
	["thanks |thank you ",{"a lot":"thanks","a lot nova":"thanks","so much nova":"thanks","my friend":"thanks","for your help":"thanks","for helping me":"thanks"}],
	["where |tell me where |so where ",{"do i have to go":"next","i have to go now":"next","i should go now":"next","should i go now":"next","should i go next":"next","do we go next":"next","do i go next":"next"}],
	["what is |tell me ",{"our mission":"next","our next mission":"next","the plan":"next","our plan":"next","my next task":"next","my task":"next","the next step":"next","your name":"who_nova","happening":"why_here","happening here":"why_here"}],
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
	for phrase: String in TAMIL.sounds(): out.get_or_add(phrase,phrase)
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
func sounds(progress: Node, tamil: bool = false) -> Dictionary:
	if tamil: return preload("res://scripts/nova_tamil_ears.gd").sounds()
	if recall().is_empty(): return phrases(progress)
	var out := phrases(progress).duplicate()
	for sound in learned: if _meant.has(learned[sound]) and not out.has(sound): out[sound] = learned[sound]
	return out

func asked() -> String: return _asked
func drop() -> void: _asked = ""      # she waits for no yes any more

## Broken English, or words round it that nobody expected: one strong word is
## enough to know the subject. Only asked when no whole pattern fits.
const HINTS := [
	["beat_robots",["kill","fight","beat","defeat","attack","destroy","win"]],["boss",["boss","giant","titan"]],["robots",["robot","robots","machine","machines","enemy","enemies"]],
	["shark",["shark","sharks"]],["heal",["heal","hurt","health","medkit","bandage","pain","sick"]],["water",["water","thirsty","drink"]],["food",["food","hungry","eat","fish","fishing","cook","hunger"]],
	["suit",["suit","fly","flying","power","powers"]],["dive",["dive","underwater","oxygen","swim","tank"]],["boat",["boat","ship","sail","rowboat","motor"]],
	["craft",["craft","build","make","house","fire","bonfire"]],["weapon",["weapon","gun","guns","rifle","pistol","shoot","bullet","ammo","reload"]],["wood",["wood","tree","rope"]],["metal",["metal","plastic","scrap","iron","stone"]],
	["isle_reef",["reef"]],["isle_drift",["driftwood"]],["isle_cove",["lighthouse","cove"]],["isle_volcano",["volcano","lava"]],["isle_winter",["winter","snow","ice"]],["isle_spring",["spring","forest"]],["isle_temple",["temple"]],
	["isle_home",["raft","home"]],["islands",["island","islands","land"]],["mira",["mira"]],["aeon",["aeon"]],["mother",["mother","mom","family"]],["animals",["animal","animals","boar","crocodile","bird","birds","dolphin"]],
	["next",["go","going","next","mission","task","now","do","start","where"]],["joke",["joke","funny"]],["thanks",["thank","thanks"]],["hello",["nova","hello","hi"]]]
func hint(text: String) -> String:
	var heard := tidy(text)
	for row in HINTS:
		for word in heard: if word in row[1]: return row[0]
	return ""
## A plain way to ask for a subject.
func phrase_of(id: String) -> String:
	return str(TOPICS[id].ask[0]).trim_prefix("=") if TOPICS.has(id) else ""

func _one(id: String, lines: Array) -> String:
	var turn: int = _turn.get(id,randi()%lines.size());_turn[id] = turn+1
	return str(lines[turn%lines.size()])

## `guess` is what the ears think of when they are not sure.
## Answers in the language he spoke, without a switch for it.
func reply(text: String, player: Node, guess: String = "") -> Dictionary:
	return _reply(text,player,guess,TAMIL.spoken(text))
func _reply(text: String, player: Node, guess: String, tamil: bool) -> Dictionary:
	var progress := player.get_node("SurvivalProgression");var director := player.get_node_or_null("RobotDirector")
	var out := {"id":"","lines":[],"follow":"","note":"","end":false}
	if text.strip_edges().is_empty(): out.lines = [DEAF];return out
	var id := find(text,progress)
	if tamil:
		for later in ["_truth","_met"]: if TOPICS.has(id+later) and _open(TOPICS[id+later],progress): id += later;break
	if not _asked.is_empty():
		var open := _asked;_asked = ""
		if id in ["yes","okay"]: text = open;id = find(open,progress);out.agreed = true
		elif id=="no": out.lines = [ONCE_MORE];out.id = "no";return out
	if id.is_empty() and not guess.is_empty():
		_asked = guess;out.id = "meant";out.lines = [_one("meant",MEANT)];out.note = guess.to_upper()+"?";return out
	if id.is_empty(): id = hint(text)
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
		var item := TAMIL.item(text) if tamil else _item(text)
		if not item.is_empty():
			out.lines = [RECIPE];var cost: Dictionary = Inventory.craft_cost(item) if Inventory.ITEM_RECIPES.has(item) else Inventory.recipe_cost(item)
			var parts := PackedStringArray()
			for part in cost: parts.append("%s %d/%d"%[part,mini(Inventory.total(part),int(cost[part])),int(cost[part])])
			out.note = item.capitalize()+" · "+", ".join(parts)
	if topic.has("isle"):
		var spot := _place(player,str(topic.isle))
		if spot!=null and spot!=_isle(player): out.lines.append_array(_way(player,spot.global_position))
	if tamil and kind!="again": out.lines = TAMIL.lines(out.id,out.lines)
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
