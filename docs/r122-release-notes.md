# R122 — station announcements, people who walk, a busier lineside; a 479-service day (10 December 2026, local)

Everything in R121 (`docs/r121-release-notes.md`), with the changes below. Saves from R121 and earlier
were made on another day's timetable.

## Stations
- **Announcements.** The public address says trains arriving, arrived, ready to leave and running late,
  through the speakers on the platform you are near; quieter from inside a train. The mixer has
  **Station announcements** under Overall. The voice is a placeholder: English only, Windows' own voice
  (`docs/station-announcements.md`).
- **Information screens** name the platform they hang over in an amber plate (an island's screen names
  both) and mark that platform's trains.

## People
- **Walking** has knees and elbows, feet that stay planted, and a stride that follows the speed.
- **Standing and seated people move:** weight from leg to leg, glances along the line, six ways of
  standing, heads and hands in the coaches, the odd one dozing.
- **Clothes and skin:** colours from palettes for each garment, natural browns, grey hair on some.
- **The waiting crowd on platforms** is now the same detailed figures as the train's passengers (it was
  the older crude ones), with three more: a schoolboy, a woman with a shoulder bag, a man with an office
  bag. Far people use lighter models, so the cost is the same as before.
- Boarders face the door; people leaving walk off at their own speeds.

## Beside the line
- **Railway:** gang huts with their boards, ballast heaps on the cess, rows of white cabinets, boundary
  pillars (`docs/pway-scenery.md`).
- **Villages:** backyards (washing lines, wash stones, firewood, tanks, sheds), half-built houses, lane
  shops with painted boards, wayside shrines and chapels, bus sheds, painted boundary walls, hoardings,
  litter on the verge near houses (`docs/village-scenery.md`).
- **Land and water:** water hyacinth on ponds and canals, areca palms by houses, rubber holdings on the
  Kottayam line, Chinese fishing nets at Kochi, Vaikom and Kollam, straw stacks and other paddy things
  (`docs/land-scenery.md`).

## Smaller things
- A wiper blade turning back no longer drags in the drops beyond the end of its stroke.
- The Save and Load pages open at once (a small index beside each save; the first opening still reads
  old saves once).
- **Leave without saving** beside Save recovery & continue.

## The day: Kerala Round the Clock, 479 services
- **Four full-length trains between Kozhikode and Nagercoil by Kottayam:** L255 local 10:20-21:01, L256
  local overnight 19:00-05:11, M151 mail 13:55-22:08, M152 mail overnight 23:40-07:34. They replace L228
  and L229. The quiet-hour locals from L227 on have new numbers.
- **Dispatcher rule `follow_main`:** a train that does not stop is no longer sent early through a slow
  loop because the train ahead is still passing on the main line.
- **How it runs** (re-made on this PC): a normal day 479/479 with no safety event, the longest wait 21.6
  minutes (25.4 before), four calls waiting over 20 minutes and none over 30. With K1 held ten minutes at
  its 07:07 departure: 479/479, no safety event, the longest wait 24.3 minutes, three over 20, none over 30.
- **Benchmark:** the arrival is now L114 into Ernakulam Junction at 13:40. Reports made before R122 rode
  another train and do not compare with new ones.

## Known
- Nobody has listened to the announcements in play yet; their level and sound are first settings.
- People: the schoolboy's backpack is a plain box; faces are dim at night with the lamp behind them;
  umbrellas sit at one height.
- The new scenery's cost was measured in six still views (the same or lower than without it), not while
  driving.
