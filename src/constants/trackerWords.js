// The words trackers are named with, and the emoji each one means (D-72,
// utils/trackerMark.js): what a name picks for itself as it is typed.
//
// Written by hand, because the emoji dataset's own keywords are not made for
// this: by them "Drink water" is a teapot, "Blood pressure" a vampire and
// "New recipes" a new moon. A word here is one that says what a tracker IS.
//
// A line is an emoji and its words, lower case, without accents. Plurals, -ing
// and -ed come by themselves ("run" is runs and running too), so a form is
// written out only where it means something else ("train" is the train,
// "training" the gym). A hyphen joins words that count only together
// ("blood-pressure"), small words between them left out ("walk-dog" is "Walk
// the dog"). A word is on one line only (check-tracker-mark).
//
// No imports: the iOS app reads the same lines (ios/Tools).

export const TRACKER_WORDS = `
🏃 run jog sprint marathon ultramarathon parkrun trail-run half-marathon treadmill cardio couch-to-5k runner
🚴 cycle bike ride cyclist peloton spin-class bike-ride cycle-work bike-work
🚲 bike-maintenance bike-service bicycle bike-repair
🏊 swim pool lap water-swim cold-water-swim open-water-swim pool-swim swimmer
🤽 water-polo
🚶 walk stroll
👟 step shoe trainer sneaker
🥾 hike hill ramble trek munro
🏋️ strength lift weight-training weight-lift weightlift powerlift deadlift bench bench-press squat barbell kettlebell dumbbell overhead-press crossfit strength-training
💪 workout exercise gym fitness training push-up pushup pull-up pullup chin-up press-up plank ab bicep hiit burpee sit-up situp muscle arm-day push-day pull-day creatine rehab back-day chest-day core dip
🦵 leg-day knee leg
🤸 stretch mobility gymnastics flexibility handstand cartwheel calisthenics warm-up pilates foam-roll
🧘 meditate meditation yoga mindful mindfulness breathwork breathe calm zen mantra
🧗 climb boulder
🏄 surf surfboard paddleboard
⛷️ ski ski-day
🏂 snowboard
⛸️ ice-skate figure-skate
🛹 skate skateboard
🛼 rollerblade roller-skate
🚣 row erg
🛶 kayak canoe paddle
⛵ sail
🤿 dive scuba snorkel
🎣 fishing angling
⚽ football soccer
🏀 basketball
🏈 american-football nfl
🏉 rugby
🎾 tennis padel
🏸 badminton
🏓 table-tennis ping-pong pickleball
⚾ baseball
🏐 volleyball netball
🏏 cricket
🏒 hockey
⛳ golf
🎳 bowling
🎯 dart focus focus-time aim target-practice deep-work close-ring activity-ring bullseye
🏹 archery
🎱 billiard snooker
🥊 boxing kickboxing sparring
🥋 karate judo bjj jiu-jitsu jiujitsu martial-art taekwondo aikido mma
🤺 fencing
🤼 wrestle
🏇 horse-ride horseback equestrian
🏆 trophy tournament competition championship achievement win won match
🏅 race race-training medal race-day
💃 dance zumba salsa tango
🩰 ballet barre
💧 water hydrate hydration drink-water glass-water glasses-water
😴 sleep nap insomnia power-nap
🛏️ bed bedtime early-night make-bed lie-in
⏰ wake wake-up alarm get-up up-early early-start early-rise
🌙 dream dream-journal moon ramadan
⚖️ weight weigh weigh-in bmi body-weight body-fat body-mass
❤️ heart heart-rate pulse hrv resting-heart-rate rest-heart-rate love
🩺 blood-pressure doctor gp checkup check-up health nurse
🩸 period blood glucose blood-sugar menstrual menstruation cycle-day donate-blood
💉 injection vaccine vaccination jab insulin testosterone hrt
💊 medication medicine med pill tablet antibiotic antidepressant prescription supplement magnesium melatonin dose ibuprofen painkiller paracetamol iron
🍊 vitamin orange
☀️ vitamin-d sun sunlight sunshine sunny summer daylight morning-light morning-sun solar
🤒 symptom ill illness sick sickness fever flu flare flare-up
🤕 headache migraine pain ache injury hurt back-pain
🤧 allergy sneeze hayfever hay-fever cold
🫁 breath lung asthma inhaler
🦷 floss tooth teeth dentist dental retainer mouthwash orthodontist
🪥 brush toothbrush brush-tooth brush-teeth
🧴 skincare skin skin-care lotion moisturise moisturize moisturiser moisturizer sunscreen spf acne retinol eczema face-mask
🚿 shower cold-shower water-garden water-flower
🛁 bath
🧖 sauna spa steam-room facial hot-tub
💆 massage physio physiotherapy acupuncture chiropractor osteopath physical-therapy
💇 haircut hair hairdresser barber
💅 nail manicure
🪒 shave
🧼 soap hygiene wash wash-hand
🧠 brain memory adhd mental-health concentration seizure pub-quiz quiz
😰 anxiety anxious panic worry panic-attack
😮‍💨 stress overwhelm
🙂 mood feeling feel emotion wellbeing
😊 happy happiness joy smile
😂 laugh
😢 sad sadness cry tear
😠 angry anger temper
🥱 tired tiredness fatigue yawn
⚡ energy electricity power electric
💭 therapy therapist thought counselling counseling reflect reflection affirmation
🚽 toilet poop poo bowel pee stool
🧍 posture stand stand-desk
❄️ snow ice-bath cold-plunge cold-exposure winter frost
🔥 calorie kcal fire burn
🤰 pregnant pregnancy
👂 ear hearing tinnitus
👓 glasses eyesight contact-lens eye-exercise
🚬 smoke cigarette cig ciggie tobacco cigar
🚭 quit-smoking stop-smoking no-smoking smoke-free no-cigarette nicotine quit-smoke stop-smoke no-smoke
💨 vape
🍺 alcohol beer pint ale lager pub
🧃 alcohol-free no-alcohol juice dry-day dry-january no-drinking
🍷 wine wine-journal
🍸 cocktail gin martini
🥃 whisky whiskey bourbon rum
🌱 sober sobriety recovery garden garden-log plant grow seed compost allotment weed-garden
🌿 weed cannabis herb seedling seedlings-plant
🎰 gamble casino lottery bet slot
🍬 sugar sweet candy
🍫 chocolate
🍩 doughnut donut
🍟 fast-food junk junk-food chip fries crisp
🍪 snack cookie biscuit
🥤 soda coke cola fizzy soft-drink energy-drink smoothie protein-shake
🥡 takeaway takeout
📱 phone screen screen-time scroll social-media instagram tiktok twitter facebook reddit doomscroll phone-time
📵 no-phone phone-free screen-free no-screen no-social-media digital-detox no-scrolling
☕ coffee espresso caffeine latte cappuccino cold-brew cafe coffee-shop
🍵 tea matcha
🍳 cook breakfast cook-dinner cook-home
🥚 egg
🍽️ dinner meal supper family-dinner
🥪 lunch sandwich packed-lunch
🥗 salad diet meal-prep meal-plan healthy-eating healthy-meal healthy-food eat-healthy eat-well nutrition
🥦 veg vegetable veggie greens fruit-veg fruit-vegetable broccoli vegan vegetarian plant-based meat-free meatless
🍎 fruit apple
🥩 protein meat steak red-meat
🌾 fibre fiber grain wheat gluten spring-planting crop
⏳ fast intermittent-fasting
🥘 recipe stew casserole
🍞 bread bake loaf toast sourdough
🍰 cake dessert pudding
🥣 cereal soup porridge oat pet-meal
🍕 pizza
🍜 noodle ramen new-food food-try
🍴 restaurant eat-out dining dine-out
🛒 grocery shop shopping supermarket
🧾 receipt tax expense bill invoice grocery-spend term-paper water-bill electricity-bill
🍯 honey
🥛 milk dairy
🧂 salt sodium
🎸 guitar bass
🎹 piano synth
🎻 violin viola cello fiddle
🥁 drum percussion
🎺 trumpet
🎷 sax saxophone jazz show-play
🪈 flute recorder clarinet oboe
🪕 banjo ukulele
🎤 sing vocal choir karaoke gig concert live-music
🎵 song music tune playlist apple-music
💿 album vinyl
🎧 audiobook headphone new-artist
🎙️ podcast
🎼 compose composition songwriting
🎚️ record-ep mixing music-production
✍️ write author blog-post manuscript novel script memoir
📝 word essay poem poetry homework assignment morning-page exam test note-taking blog
📓 journal diary writing-log
📖 story bible scripture quran torah devotional first-draft revise revision
📄 page
📚 book library bookshelf bedtime-story comic manga
🎓 course degree university college uni class lecture graduate school lesson homeschool thesis phd dissertation
🎨 paint art watercolour watercolor creative colouring creativity
✏️ draw sketch doodle
🖌️ calligraphy brush-lettering studio
🖼️ museum gallery exhibition finish-piece piece
📷 photo photography camera film-photography
📸 selfie snapshot family-journal
🎬 film movie
🎟️ cinema ticket
📺 tv telly television series episode netflix youtube tv-show anime
🎭 theatre theater acting improv musical drama
🧶 knit knitting crochet yarn sweater jumper
🧵 sew quilt embroider embroidery cross-stitch
🏺 pottery ceramic clay
🪚 woodwork woodworking carpentry
🪵 wood firewood
🎮 gaming video-game playstation xbox nintendo game-play
🎲 board-game game-night dnd dungeon-dragon rpg tabletop d-d
🧩 puzzle jigsaw crossword wordle sudoku
♟️ chess
🃏 card-game poker
🧱 lego
🪄 magic
📰 article news newspaper newsletter zine magazine
🗣️ language spanish french german italian portuguese japanese korean chinese mandarin cantonese arabic hindi russian dutch swedish norwegian danish finnish polish turkish greek welsh irish gaelic hebrew latin english duolingo speak public-speaking conversation pronunciation
🤟 sign-language asl bsl
🔤 vocab vocabulary new-word alphabet
🗂️ flashcard anki filing
🧮 math maths algebra calculus
🔬 science lab chemistry biology physics research
💻 code coding program programming leetcode computer laptop website software github commit
💼 job job-application interview office career client overtime shift
🤝 meeting network networking customer one-on-one
📥 inbox inbox-zero
📧 email
💰 money income salary wage budget pay-day payday
🏦 saving save-money bank pension
💸 spend spending impulse-buy impulse
🪙 no-spend crypto bitcoin coin
📈 net-worth invest investment stock sale growth revenue word-day
💳 debt credit credit-card
🔁 subscription
🏠 house home rent mortgage
🔧 repair fix diy home-upkeep upkeep maintenance oil-change mechanic
🚀 launch ship startup ship-something
💡 idea side-project invention side-hustle
🛠️ tool build project work-log
📊 report data statistic presentation
🗓️ planner calendar schedule appointment plan-day plan-week weekly-review weekly-plan
✅ todo to-do task checklist
⏱️ pomodoro timer stopwatch
📞 phone-call call-friend call-family call-mom call-mum call-dad phone-mum phone-mom phone-dad mum mom dad parent grandma grandparent cold-call call-parent call-grandma
👥 friend social socialise socialize people follower new-follow subscriber
👪 family family-time
🎡 outing family-outing day-out
🧒 kid child children toddler
👶 baby newborn tummy-time
🍼 bottle formula baby-feed baby-feeding baby-bottle
🤱 breastfeed breastfeeding nursing
🧷 nappy diaper
💑 date-night partner wife husband girlfriend boyfriend relationship marriage
✉️ letter postcard mail
💛 kindness kind compliment random-act
🤗 hug cuddle
💋 kiss
🎁 gift present
🎉 party celebrate celebration birthday-party
🎂 birthday
🙋 volunteer
🎗️ charity donate donation fundraise
🙏 gratitude grateful pray prayer thank thankful salah good-thing
📿 rosary dhikr
⛪ church mass
🕌 mosque
🕯️ candle sabbath shabbat
🧹 tidy sweep hoover vacuum housework clean-house clean-kitchen clean-bathroom clean-room
📦 declutter parcel package
🧽 chore dish washing-up wash-up dishwasher scrub
🧺 laundry washing-clothes picnic crop-yield
🪣 mop
🗑️ bin rubbish trash garbage litter-pick
♻️ recycle plastic
🪴 houseplant water-plant repot
🌳 outside outdoor tree nature forest time-outside park touch-grass
🌻 flower sunflower garden-time
🍂 autumn leaves rake
🚜 farm field-note mow mow-lawn lawn tractor
🐄 cow cattle livestock
🥕 harvest carrot
🫙 preserve jar
🐔 chicken hen
🐝 bee hive beekeeping
🐕 dog puppy walk-dog dog-walk
🦴 dog-training bone
🐈 cat kitten litter
🐾 pet vet
🐎 horse
🐟 fish
🐠 aquarium fish-tank
🐇 rabbit bunny
🐹 hamster guinea-pig
🐦 bird birdwatch birdwatching
🦋 bluesky skeet butterfly bluesky-post
✈️ flight fly trip travel plan-trip airport plane
🏖️ holiday vacation beach
🗺️ country place map city state
🏕️ camp campfire
⛺ tent night-outdoors nights-outdoors
🚗 car drive mileage road-trip parking car-park
⛽ fuel petrol gas diesel
🚆 train railway
🚌 bus commute
🚇 subway metro tube
🏍️ motorbike motorcycle
🛴 scooter
🌡️ temperature thermometer
🌧️ rain rainfall
🌤️ weather
🌅 sunrise
🌇 sunset
⭐ star point review
🔭 stargaze stargazing astronomy telescope
🌊 sea ocean wave tide
💬 message reply text chat comment
📣 marketing campaign mention shoutout
🔗 link
🔖 quote bookmark
🧳 pack luggage suitcase
🛋️ rest rest-day sofa couch room-makeover relax
🧪 experiment
🏥 hospital
🍄 mushroom forage
🎄 christmas advent
🎃 halloween
👔 clothes outfit ironing
💍 wedding ring
🌍 carbon climate environment planet earth
🔑 key
🔋 battery recharge
🥔 potato
📒 sketchbook scrapbook
❤️‍🔥 sex intimacy libido
🐛 bug-fix bug
⌚ apple-watch
🧊 ice
🍌 banana
🍓 strawberry
🫐 blueberry berry
🥑 avocado
🍅 tomato
🌶️ chilli chili pepper
🧄 garlic
🧅 onion
🥒 cucumber
🥜 nut peanut
🧀 cheese
🍔 burger hamburger
🌮 taco
🍣 sushi
🍝 pasta spaghetti
🍚 rice
🍦 ice-cream
🥞 pancake
🍿 popcorn film-time watching-time
🐢 turtle tortoise
🦊 fox
🦉 owl
🦆 duck
🐍 snake
🦖 dinosaur
🦄 unicorn
🐐 goat
🐑 sheep
🐖 pig
🕷️ spider
🐜 ant
🌵 cactus
🌹 rose
🌷 tulip
🌈 rainbow pride
🌋 volcano
🏔️ mountain peak summit
🌉 bridge
🏰 castle
🎢 rollercoaster theme-park
🛝 playground
🎪 circus festival
🚁 helicopter drone
🪁 kite
🤹 juggle
🪩 disco club-night
🎈 balloon
👑 crown
💎 gem jewellery jewelry
💄 makeup make-up lipstick
🕶️ sunglasses
🎒 backpack rucksack school-run
🔨 hammer
🧰 toolbox
🧲 magnet
🔦 torch flashlight
📻 radio
🗳️ vote
⚔️ sword battle
🤖 robot ai
🔮 tarot horoscope
🪢 skipping jump-rope skip-rope
🏞️ national-park
🌌 aurora
📏 waist
🪜 stair
👻 ghost
`

// Words that are in many names and seldom what the tracker is about ("Morning
// run" is a run): their emoji only when nothing else in the name has one.
export const LIGHT_WORDS = `
🌅 morning
🌆 evening
🌙 night
⏱️ time hour minute
📖 read study
🎯 practice
💼 work
🎓 learn
🎮 game play
🍽️ eat food
🥤 drink
🧹 clean
📞 call
🥣 feed
📺 watch show
🎧 listen
🗓️ plan week month
📅 day date
📝 note draft
🛍️ buy
🛠️ make
🏁 finish
🏃 5k 10k
✨ new routine
💙 like
📮 post submission
`

// The label colour each of these emoji is given by hand, where the one its own
// pixels come to (constants/emojiColours.js) isn't the one to wear: people,
// whose clothes say nothing, things drawn in white or grey, and the family a
// thing belongs to (music is Plum, as first run's guitar is).
export const PICKED_COLOURS = {
  brick: '🏃 👟 🎬 💃 🍷 🧁 🏇 🧗 🎲 🎳 ⛷️ 🤺 🤼 ⏰ 🎟️ 📅',
  slate: '🦋 🚴 🏊 🚣 🏄 😴 🛏️ 💻 ✉️ 🤽 🧖 🚗 😢 😰 😮‍💨 🗣️ 🏦 📷 📸 🧹 🗓️',
  mustard: '📚 📖 📝 🙏 🙋 🍊 🌙 🎭 🏆 🏅 🤝 ✏️ 🎨 🌅 💰 🪙 ⭐ 🍳',
  moss: '🧘 🚶 ⚖️ 💸 💊 🌱 🪴 🌿 ♻️ 🏕️ ⛺ 🐢 🥗 ⛳ 🧍 🛒 🚜 🗺️ 🌍',
  plum: '🎸 🎹 🎵 🎧 🎤 🎼 🎙️ 🎷 💿 🎮 🕹️ 🎚️ 💭 🔮 🪩 🎓 🧠 ✍️ 💅 🪄 🤸 🎻 🎺 🙂',
  kraft: '🏋️ ☕ 📓 🐾 🐕 🐈 🏠 🧶 🪵 📦 🏺 🍞 🐎 🪚 🍂 🪕 🦴 🥪 🐐 🏹',
}
