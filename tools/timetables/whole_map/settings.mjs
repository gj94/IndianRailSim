// What the whole-map planner books by (docs/whole-map/planner.md). Minutes unless said.
// Nothing here names a station, a line or a train.
export const CLASSES = ['vb', 'sf', 'mail', 'local'];
export const RANK = { vb: 3, sf: 2, mail: 1, local: 0 };
export const LETTER = { vb: 'V', sf: 'S', mail: 'M', local: 'L' };
export const PRIORITY = { vb: 95, sf: 75, mail: 55, local: 30 };
export const CATEGORY = { vb: 'vb', sf: 'superfast', mail: 'mail', local: 'local' };
export const CAP = { vb: 130, sf: 110, mail: 110, local: 110 };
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
  depotRun: 300, noDepot: 180,
  // Where rakes come out of a depot one way onto so many roads or more, one of these is always free.
  spareFrom: 3,
  // A train that can use so many roads or fewer at a station needs its road free from when it comes into the last single-line
  // section before it; and what it costs others, who have a choice, to stand on such a road (for one of two: half).
  startClear: 1200, startSoon: 8,
  fewRoads: 2, approachShort: 420, scarceRoad: 4, branchShare: .6,
  // At a station without a depot a rake goes out again so long after it came in, at the soonest; and a start that would
  // need one more rake overnight than there is room for waits at most so long for the next one to come in.
  turnUnit: 600, turnLoco: 1200, turnWait: 5400,
  // A rake that has ended its journey keeps its platform so long, where stays.json has no measured time.
  ended: { unit: 480, loco: 1080 }, endedLeast: 480, endedSpare: 120,
   dwell: 60, shortTrain: 400, locoDwell: 78, majorDwell: 120, bigDwell: 300, bigFaces: 5, turnSpare: 120, portalMps: 70 / 3.6,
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
  shift: .06, shiftFar: .25, mainStand: 1.5, otherRoad: .15, secondRoad: 4,
  // A road on the other side of the running lines, where one on the train's own side would do: it cuts across the traffic the other way.
  acrossRoad: 3,
  // Worth of going where nothing goes the same way for `lonely` minutes before and after, by class.
  lonely: 50, company: [2, 6, 8, 12],
  // How far a train that does not exist, or runs at other times on other days, may go to fill a gap.
  freeMove: { invented: 120, pattern: 45, published: 0 },
  // The furthest a train may be from its own time, whatever is gained by it (minutes, by evidence): one that fits
  // only further off is left out and reported.
  farthest: { invented: 720, pattern: 90, published: 60 },
  // A gap by day is empty from three times the line's usual headway on, within these minutes; a train sent to
  // fill one goes at most so far from its own time (by evidence).
  // By night three hours are empty on a line that is busy by day (so many trains a day that way), at half the weight.
  gapLeast: 60, gapMost: 180, nightGap: 180, nightBusy: 20, nightWeight: 1, sendMost: { invented: 480, pattern: 90, published: 45 },
  lateMost: 100,
};
