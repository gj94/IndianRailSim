# Junctions and stations against the map: what was found (6 December 2026)

The user asked whether the game's junctions are laid like the real ones, after seeing the
Kottayam line join Kayamkulam on one track. Four pieces of research, all from the
OpenStreetMap extract of 6 October 2026 (the only source; not checked against imagery or
railway diagrams). **Nothing is changed yet.** Every rebuild below is a layout change: a new
day, and the layout's owner's work.

| Place | Verdict | What it costs in play | Write-up |
|---|---|---|---|
| **Kayamkulam** | **wrong** | The real station has four through roads, a pair for each line, and eight crossovers north of the platforms. The game brings the double Kottayam line in on a 188 m single lead onto one coast track: one Kottayam train at a time, and each departure crosses the coast line's throat. | `kayamkulam-junction.md` |
| **Shoranur, Nilambur branch** | **wrong** | The real branch is its own track from platform 1. The game hangs it off the Kozhikode Down main 1.1 km out, so Nilambur trains cross the west throat (waits of 24 to 132 s in the day's audit). | `shoranur-junction-research.md` |
| **Shoranur, east end** | simplified | Both legs are single on the map too, but each is fed from its own side of the yard. In the game every road meets at one point, so a Thrissur-leg move and a Palakkad-leg move never happen together (about 2.5 minutes of waits a day). | same |
| Shoranur, A and B cabins, chord | right | Within 1 to 4 m of the map. | same |
| **Thrissur** | **wrong** | The game's Up road lies on the mapped Down main and its loop is on the east side, where nothing is mapped; the real extra roads are all on the west. Guruvayur trains reverse here. | `punkunnam-junction.md` |
| Punkunnam (Guruvayur branch) | right | One turnout and one crossover, as mapped, within about 2 m. | same |
| Guruvayur terminus | simplified | Right layout; roads 1,040 m against a real 510 m platform. | same |
| Ernakulam, Kottayam leg, chord, D cabin | right | Within about 1 m (the re-lay of 5 December). The real Kottayam line does come in on a single leg here. | `ernakulam-junction.md` |
| **Ernakulam, north throat and yard line** | simplified | Real mains 4.5 m apart with five crossovers in 400 m; the game has two, mains 14 m apart. Kottayam trains cannot reach platform 1 or the through line; yard moves share the leg's first 40 m. | same |
| **Podanur** | simplified, one part **wrong** | No triangle exists. The game's Down main lies on the road that is really the Pollachi line's; its crossovers are 318 m at 30 km/h where the real ones are about 90 m. No Bypass or Pollachi line. | `palakkad-line-junctions.md` |
| Coimbatore | about right | Station within 8 m; the track to the portal leaves the mapped line. | same |
| Palakkad Junction | about right | Two east-end crossovers the map does not show. | same |
| Ghat, Kanjikode to Madukkarai | lines right, ends simplified | Down on mapped line B, Up on line A, within 2 to 5 m. Kanjikode has no loop for westbound trains (the map attaches the middle loop to the Up main); Walayar has no link between A and B (mapped as sidings). | same |

## Order of worth, as I read it

1. **Kayamkulam**: the busiest junction on the map and the furthest from the real one.
2. **Shoranur's Nilambur branch**: wrong, with measured waits.
3. **Thrissur**: wrong side, and the reversing point for the Guruvayur trains.
4. **Ernakulam's north throat** and **Podanur's Down main**: simplified in ways that take
   platforms or speed away.
5. The ghat's missing links and Shoranur's east end: smaller.

## A correction to the track-kink survey

`track-kinks.md` lists 65 and 55 degree turns between Kanjikode and Ettimadai as the worst on
the map. The Palakkad research finds these are **not bends in the mapped track**: they are
position jogs of 1 to 4 m where a split's own track joins the main track
(`KJKD_WRA_D0`, `WRA_ETMD_D8`, `ETMD_MDKI_D4`/`D0`), and `WRA_ETMD_U4 -> U5` is a
zero-length first segment the survey reads a heading from. The fix is in how the game joins
those pieces, not in re-surveying the line. Not yet re-checked by the survey's author.

## Not covered

- Nagercoil (a real junction; the game ends in a portal standing in for both routes).
- The thirty places where a single line opens into a station's two roads
  (`<code>_LLEAD` / `_RLEAD`).
- Kollam, Kozhikode, Thiruvananthapuram and the other stations' own roads.
