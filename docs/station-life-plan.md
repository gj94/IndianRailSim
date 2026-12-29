# What makes a South Indian platform, and what ours lack

Written 28 December 2026 from about 290 photographs on Wikimedia Commons, looked at beside the game's own
pictures. No photograph is used in the game; they were only looked at. The private reference frames named in
`docs/station-dressing.md` were looked at as well and are only described here.

The map has 199 stations: 21 major, 35 town, 86 small, 56 halts and one block post with no platform.
"Cost" is what the work costs, then what it is expected to cost the frame (a guess until measured).

## Ranked

| # | What a real platform has | What ours has | Stations | Cost |
|---|---|---|---|---|
| 1 | Things standing along the back and between the columns: rows of steel seats, stalls hung with packets, barrows, sacks, bins, water points, notice stands. Never evenly spaced; thick near the office, thin at the ends | A bench or a bin every 22 m, one trolley, one tap | 198 | models and placement; one draw a kind |
| 2 | Floor up to the station building's wall | At the big stations a dark trench with weeds, 0.6 to 1 m wide, between platform and building | about 20 (to be counted) | small; almost nothing |
| 3 | 6 to 12 m of width; masts, trees, name boards stand *in* the platform | Side platforms are 3.4 m; masts and trees stand behind the fence | about 170 | a paved apron behind the back edge where there is room; large, needs the walker's map |
| 4 | Trees on the platform with a round seat, garden beds with whitewashed bricks, pots at the columns, bougainvillea | None | 150, most at small stations and halts | models here; the trees with 3 |
| 5 | Columns that carry something: diamond name plates (at twelve stations photographed), switch boxes, conduit, horn loudspeakers, downpipes, old bills | White box with a black and white foot, a fire board, a notice board | 198 | small |
| 6 | Shed roofs seen from below: purlins, lattice or gusseted columns with big sloping brackets, tube lights on arms; short three-column shelters at halts | One section everywhere, smooth underside | 198 | medium; more triangles in the station batch |
| 7 | Parcels in transit: iron barrows, carts of water bottles, fish boxes, motorcycles packed in straw, guards' line boxes | One barrow at some stations | 56 junctions and towns, one or two pieces at small ones | in kit 1 |
| 8 | The office front: blue boards in three languages, papers on the wall, grilles, wires, fire buckets on a stand, the table of signals | Doors and windows, few boards | 140 | medium |
| 9 | Advertising: flex boards hung across the shed, hoardings at the open end, painted slogans and murals on the wall | None | 100 | in kit 1 |
| 10 | People living there: families on the floor with their bags, people asleep, porters in red, tea sellers along the train, police, sweepers; goats and cats at halts | Waiting people, sellers, porters, a few asleep, a dog, crows; nobody at the 56 halts | 198 | figures exist; seats now give more of them somewhere to sit |

After these: black and white chequered and polished floors, platform ends (broken slabs, sleeper stacks,
building work), blue hanging station names, train indicator screens, water pipes and hoses between the tracks
at the big stations (that one is a clearance question), cobwebs and stains.

## What was seen, and where

* Seats, plates, plants: [Haripad](https://commons.wikimedia.org/wiki/File:Haripad_railway_station_01.jpg),
  [Haripad 2](https://commons.wikimedia.org/wiki/File:Haripad_railway_station_02.jpg),
  [Changanassery](https://commons.wikimedia.org/wiki/File:Changanasseri_Railway_Station_2.jpg),
  [Alappuzha](https://commons.wikimedia.org/wiki/File:Alappuzha_railway_station_(79705).jpg),
  [Alappuzha 2](https://commons.wikimedia.org/wiki/File:Alappuzha_Railway_station_(82769).jpg),
  [Chengannur](https://commons.wikimedia.org/wiki/File:Chengannur_Railway_Station.jpg)
* Small stations: [Kadalundi](https://commons.wikimedia.org/wiki/File:Kadalundi_Railway_Station.jpg),
  [Muthalamada](https://commons.wikimedia.org/wiki/File:Muthalamada,_Palakkad.jpg) (platform trees)
* Junctions: [Ernakulam](https://commons.wikimedia.org/wiki/File:Ernakulam_Junction_railway_station_(14664).jpg),
  [Kayamkulam](https://commons.wikimedia.org/wiki/File:Kayamkulam_Junction_railway_station.jpg),
  [Dindigul](https://commons.wikimedia.org/wiki/File:Dindigul_Junction_railway_station_(46201).jpg),
  [Madurai](https://commons.wikimedia.org/wiki/File:Madurai_1st_platform.jpg)

## What is a guess

Which station has which stall, how many barrows, which hoarding: chosen by the size of the station and its
code, not known. Fish boxes stand only at stations near a fishing harbour; the list is made from the map.
Weighing machines are rarer today than they were; they are placed at some of the larger stations only.

## Order of work

1. The kit of things and its placement (items 1, 5, 7, 9 and the beds and pots of 4).
2. The floor to the building's wall, then the apron with trees (2, 3, 4).
3. Columns and sheds (6). 4. Office fronts (8). 5. People and animals (10).

## Not built: platforms nearly empty in the small hours

At 02:30 only those who sit (`platform_settled.gd`) thin out. The waiting crowd (`platform_crowd_view.gd`), the sellers and
strollers (`platform_life.gd`) are as many as at noon. Sleepers stay. Passengers who board or get off belong to
`passenger_crowd.gd` and need nothing. What it takes:

- a share by the hour, set where `small_hours` is set (`platform_life_manager.gd`, once a second), and a fixed number
  for each person to hold against it; the two of a talking pair share one number;
- both crowds already leave out whoever is at level of detail 3: a person who is gone gets that level;
- nobody goes or comes in view: decided only when they are far off or behind the camera;
- what belongs to them goes with them, and does not know them yet: bags (`platform_luggage.gd` joins them for the whole
  station), umbrellas (`weather_umbrellas.gd`), trays and brooms (`platform_life_props.gd`), and the crowd's walkers
  who keep clear of others (`platform_crowd_moves.gd`);
- perhaps a larger share on a platform with a train due within a quarter of an hour.

## Every word on the kit, for a reader to check

The spellings are mine, from general knowledge of both languages; no speaker has read them. Station names come from the
boards the game already had (`game/station_board_names.gd`, route data).

| Where | Malayalam | Tamil | English |
| --- | --- | --- | --- |
| refreshment stall | ലഘുഭക്ഷണശാല | சிற்றுண்டி நிலையம் | REFRESHMENT STALL |
| book stall | പുസ്തകശാല | புத்தக நிலையம் | BOOK STALL |
| fruit cart | പഴങ്ങൾ | பழங்கள் | FRUIT STALL |
| tea table | ചായ · കാപ്പി | டீ · காபி | TEA · COFFEE |
| water point | കുടിവെള്ളം | குடிநீர் | DRINKING WATER |
| bins | ഉപയോഗിക്കുക | பயன்படுத்தவும் | USE ME |
| weighing machine | നിങ്ങളുടെ തൂക്കം | உங்கள் எடை | YOUR WEIGHT |
| wall, notice stand | സ്റ്റേഷൻ ശുചിയായി സൂക്ഷിക്കുക | நிலையத்தைத் தூய்மையாக வைத்திருங்கள் | KEEP THE STATION CLEAN |
| painted on the building's wall | ടിക്കറ്റില്ലാതെ യാത്ര ചെയ്യരുത് | பயணச்சீட்டு இன்றிப் பயணம் செய்யாதீர்கள் | DO NOT TRAVEL WITHOUT A TICKET |
| wall | പാളം മുറിച്ചു കടക്കരുത് | தண்டவாளத்தைக் கடக்காதீர்கள் | DO NOT CROSS THE LINE |
| wall | ജലം പാഴാക്കരുത് | தண்ணீரை வீணாக்காதீர்கள் | SAVE WATER |
| post by the office | പുകവലി പാടില്ല | புகை பிடிக்காதீர்கள் | NO SMOKING |
| fire buckets | തീ | தீ | FIRE |
| wall | മരം ഒരു വരം | மரம் வளர்ப்போம் | PLANT TREES |
| plate over a door | സ്റ്റേഷൻ മാസ്റ്റർ | நிலைய அதிகாரி | STATION MASTER |
| plate over a door | വിശ്രമമുറി | காத்திருப்பு அறை | WAITING ROOM |
| plate over a door | വിശ്രമമുറി (സ്ത്രീകൾ) | பெண்கள் காத்திருப்பு அறை | LADIES WAITING ROOM |
| plate over a door | ബുക്കിംഗ് ഓഫീസ് | பயணச்சீட்டு அலுவலகம் | BOOKING OFFICE |
| plate over a door | പാർസൽ ഓഫീസ് | பார்சல் அலுவலகம் | PARCEL OFFICE |
| plate over a door | ക്ലോക്ക് റൂം | பொருட்கள் பாதுகாப்பு அறை | CLOAK ROOM |
| plate over a door | അന്വേഷണം | விசாரணை | ENQUIRY |
| plate over a door | ശൗചാലയം | கழிப்பறை | TOILETS |
| plate over a door | റെയിൽവേ സംരക്ഷണ സേന | ரயில்வே பாதுகாப்பு படை | RAILWAY PROTECTION FORCE |
| heading of a board | റിസർവേഷൻ ചാർട്ട് | முன்பதிவு பட்டியல் | RESERVATION CHART |
| heading of a board | തീവണ്ടി സമയവിവരം | ரயில் நேர அட்டவணை | TRAIN TIMINGS |
| heading of a board | യാത്രാനിരക്ക് | கட்டண விவரம் | FARE LIST |
| heading of a board | അറിയിപ്പ് | அறிவிப்பு | NOTICE BOARD |
| heading of a board | പരാതിപ്പെട്ടി | புகார் பெட்டி | COMPLAINT BOX |
| heading of a board | പ്രഥമശുശ്രൂഷ | முதலுதவி | FIRST AID |
| painted on the wall | ഇവിടെ തുപ്പരുത് | இங்கே எச்சில் துப்பாதீர்கள் | DO NOT SPIT HERE |
| painted on the wall | ഫുട്ബോർഡിൽ യാത്ര ചെയ്യരുത് | படிக்கட்டில் பயணம் செய்யாதீர்கள் | DO NOT TRAVEL ON THE FOOTBOARD |
| painted on the wall | മേൽപ്പാലം ഉപയോഗിക്കുക | நடைமேம்பாலத்தைப் பயன்படுத்தவும் | USE THE FOOT OVER BRIDGE |

No Hindi stands on the kit itself. It is only on the diamond name plates:

| Station | Local name | Hindi | English | Plates on |
| --- | --- | --- | --- | --- |
| CLT | കോഴിക്കോട് | कोषिक्कोड | KOZHIKODE | lamp posts |
| PTB | പട്ടാമ്പി | पट्टाम्बि | PATTAMBI | lamp posts |
| HAD | ഹരിപ്പാട് | हरिप्पाड | HARIPAD | shed columns |
| KPY | കരുനാഗപ്പള്ളി | करुनागप्पल्ली | KARUNAGAPALLI | both |
| CGY | ചങ്ങനാശ്ശേരി | चंगनाश्शेरी | CHANGANASSERY | shed columns |
| MVLK | മാവേലിക്കര | मावेलिक्करा | MAVELIKARA | shed columns |
| KZC | കുലുക്കല്ലൂർ | कुलुक्कल्लूर | KULUKKALLUR | lamp posts |
| PKQ | പട്ടിക്കാട് | पट्टिक्काड | PATTIKKAD | lamp posts |
| MLTR | മേലാറ്റൂർ | मेलाट्टूर | MELATTUR | lamp posts |
| TEN | திருநெல்வேலி சந்திப்பு | तिरुनेलवेली जंक्शन | TIRUNELVELI JUNCTION | shed columns |
| DG | திண்டுக்கல் சந்திப்பு | दिंडुक्कल जंक्शन | DINDIGUL JUNCTION | shed columns |
| MMDA | മുതലമട | मुतलमडा | MUTHALAMADA | lamp posts |

The plate (white diamond, slim red ring, blue bar, three scripts) is drawn at these twelve stations only: the ones
where a Commons photograph shows it. They are of every size and in both states, from about 45 stations photographed, so
it is probably the usual plate elsewhere too. Haripad, Karunagappalli, Mavelikkara and Tirunelveli have the older one
with a broad ring lettered along its curve; the game draws the slim one for all. Kozhikode's stands beside a bare
platform in a photograph filed under Kozhikode; that it is the main station is not certain.
