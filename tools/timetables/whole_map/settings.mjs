// What the whole-map planner books by (docs/whole-map/planner.md). Minutes unless said.
// Nothing here names a station, a line or a train.
export const CLASSES = ['vb', 'sf', 'mail', 'local'];
export const RANK = { vb: 3, sf: 2, mail: 1, local: 0 };
export const LETTER = { vb: 'V', sf: 'S', mail: 'M', local: 'L' };
export const PRIORITY = { vb: 95, sf: 75, mail: 55, local: 30, empty: 10 };
export const CATEGORY = { vb: 'vb', sf: 'superfast', mail: 'mail', local: 'local' };
export const CAP = { vb: 130, sf: 110, mail: 110, local: 110 };
// Kinds of rake that may not run as fast as their class: the goods engines.
export const CAP_OF = { icf_wag9: 100, lhb_wag9: 100, wag9: 100 };
// Engines that run alone: no service to anyone, and no overtake to be proud of.
export const LIGHT = ['wag9', 'wag12'];
export const KEPT = ['K1', 'V001', 'M012', 'M014'];

export const BOOK = {
  // The order in which trains are taken up and laid down again to make room: any number is as good a rule as another, and
  // the days differ; the one here gave the best of those tried (docs/whole-map/planner.md).
  seed: 20261226,
  // Slack spread over every run, and gathered before a major station and before the end (share of
  // the running since the last such place, seconds at most).
  allowance: { vb: .045, sf: .045, mail: .05, local: .06 },
  recover: { vb: .03, sf: .035, mail: .035, local: .02 }, recoverMost: 300, recoverLeast: 30,
  endRecover: { vb: .015, sf: .02, mail: .025, local: .01 }, endMost: 600, recoverShare: .35,
  // Stops a service may hold, portals and stands for others included.
  mostStops: 72, spareStops: 2,
  // Seconds.
  gap: 180, behindGap: 138, beforeGap: 150, vbGap: 480, roadGap: 120, meetMargin: 110, routeLead: 60, crossing: 72, followMargin: 60, throatMargin: 30, foulMargin: 30, signalMargin: 42,
  // Before a journey starts its platform is kept for the rake: from when it is there out of the depot (it leaves
  // `lead` before departure, sim/depot_starts.gd, and is five minutes on the way; measured in a day run: at the
  // platform 4 to 9 min before with 12 min of lead, 10 to 14 with 20), or for the two minutes in which it is made
  // ready where there is no depot that way.
  depotRun: 300, lightRun: 60, noDepot: 180,
  // Where rakes come out of a depot one way onto so many roads or more, one of these is always free.
  spareFrom: 3,
  // A train that can use so many roads or fewer at a station needs its road free from when it comes into the last single-line
  // section before it; and what it costs others, who have a choice, to stand on such a road (for one of two: half).
  startClear: 1200, startSoon: 8,
  fewRoads: 2, approachShort: 420, scarceRoad: 4, branchShare: .6,
  // At a station without a depot a rake goes out again so long after it came in, at the soonest; and a start that would
  // need one more rake overnight than there is room for waits at most so long for the next one to come in.
  // Between two trains of one rake that stays on its platform (`forms`), and the longest it is kept for the second while that has no path.
  turnForms: 300, turnLongest: 43200,
  turnUnit: 600, turnLoco: 1200, turnWait: 5400,
  // A rake that has ended its journey keeps its platform so long, where stays.json has no measured time.
  ended: { unit: 480, loco: 1080 }, endedLeast: 480, endedSpare: 120,
  // (dwellOf: seconds at a small station for one kind of train, where it is not the rule's)
  dwell: 60, dwellOf: { emu_chn: 42 }, shortTrain: 400, locoDwell: 78, majorDwell: 120, bigDwell: 300, bigFaces: 5, turnSpare: 120, portalMps: 70 / 3.6,
  // The longest stand beyond the call's own time: with nothing passing or met, and with.
  plain: { halt: [0, 0, 0, 0], wayside: [0, 0, 0, 1], loop: [0, 1, 3, 5], major: [2, 5, 8, 10] },
  booked: { halt: [0, 0, 0, 0], wayside: [0, 0, 0, 1], loop: [5, 9, 12, 12.5], major: [6, 12, 16, 20] },
  // The longest stand at a small station in all, the call with it.
  minorMost: 15, majorMost: 20,
  // What a minute costs, by class (vb, sf, mail, local): on the way, and beyond that standing.
  time: [4, 2.4, 1.6, 1], plainMajor: .5, plainMinor: 2, plainFlat: 2, bookedMinute: .56, longFrom: 8, longMinute: 2,
  technical: 1, passed: [0, 19, 22, 16],
  // The most of a journey spent standing beyond the calls' own times (docs/timetable-realism.md), and minutes always allowed.
  standShare: [.06, .07, .13, .19], standFree: 8, passedMost: 3,
  // (`shiftClose`: a train of a close service, `on_time` in its row, that goes at another minute takes the place of the next.)
  // `realFar`: what each minute costs a train with published times that goes more than `realFree` minutes from them; above 0 none of them is sent into an
  // empty hour either. (0 in the 733-train day; the owner's plan with the line to Chennai puts real times before overtakes: 1.)
  realFar: 0, realFree: 10,
  shift: .06, shiftClose: .5, shiftFar: .25, mainStand: 1.5, otherRoad: .15, secondRoad: 4,
  // A road on the other side of the running lines, where one on the train's own side would do: it cuts across the traffic the other way.
  acrossRoad: 3,
  // Worth of going where nothing goes the same way for `lonely` minutes before and after, by class.
  lonely: 50, company: [2, 6, 8, 12],
  // Real trains that run so many days a week are daily ones. Of every kind of rake at least so many trains, and on every piece of line so
  // many stopping trains each way, go before the trains of some days and those made to fill the day (grades.mjs). What a train left out
  // costs the day, by that order: the more the faster it is, and among those of some days and the fillers the more the higher it stands by worth; a real daily one is
  // worth several others. `idle`: a stand at a small station so long (seconds beyond its call) with nobody going by is looked at again.
  // Not asked of the suburban EMU (wider than these lines allow, tests/test_track_fouling.gd). The goods engines count by engine,
  // whatever they haul.
  unfit: ['emu'], sameEngine: { icf_wag9: 'wag9', lhb_wag9: 'wag9' }, dailyFrom: 5, fewest: 4, service: 5, missing: [1000, 500, 160], missingRank: .25, missingWorth: .5, missingVital: 4, idle: 240,
  // The most trains on the railway at once, standing rakes counted.
  atOnce: 135,
  // How a run counts them (mend.mjs): a rake comes out of the yard so long before its start, a train from beyond the map is there a little
  // before its time, an ended one until its rake is in the yard. Measured on the fourth edition's two trial days.
  rakeOut: 1260, shownBefore: 120, rakeHome: 1380,
  // Where a finished day is changed: minutes in which stopping trains are wanted most, the longest time between two of them then, and the dead of night.
  commuter: [[360, 600], [960, 1200]], commuterGap: 150, dead: [[45, 255], [1485, 1695]],
  // The most of the day a single-line piece may be in use, both ways together with the margin of a meeting: the usual figure for lines
  // with trains of many speeds (UIC leaflet 406). Beyond it a late train finds no gap to meet the others in.
  bear: .6,
  // The look for trains that overtake many or are overtaken by many: how many, how many trains of either sort, from which count on a
  // train is tried, what being passed is worth to those moved for it, how near they go by, how much further than usual they
  // may be moved, overtakes the day may lose by one move, and how far a fast one's own start may go for it (seconds, within its row).
  many: 10, manyTrains: 5, manyFrom: 5, manyWorth: 30, manyNear: 4800, manyWiden: 1200, manyLoss: 3, manyShift: 2700,
  // How far a train that does not exist, or runs at other times on other days, may go to fill a gap.
  freeMove: { invented: 120, pattern: 45, published: 0 },
  // A made-up train with seats alone (these kinds, and those called so) keeps the hours it was given within so many minutes: its far end is off the map, and
  // nobody boards it there at night.
  seatsOnly: ['vb8', 'vb16', 'vb8o', 'vb16o', 'tejas', 'ddeck'], seatsNames: ['Intercity', 'Shatabdi'], seatsMove: 60,
  // The furthest a train may be from its own time, whatever is gained by it (minutes, by evidence): one that fits
  // only further off is left out and reported.
  farthest: { invented: 720, pattern: 90, published: 60 },
  // A gap by day is empty from three times the line's usual headway on, within these minutes; a train sent to
  // fill one goes at most so far from its own time (by evidence).
  // By night three hours are empty on a line that is busy by day (so many trains a day that way), at half the weight.
  gapLeast: 60, gapMost: 180, nightGap: 180, nightBusy: 20, nightWeight: 1, sendMost: { invented: 480, pattern: 90, published: 45 },
  lateMost: 100,
};
