# The trains of the whole-map day

`tools/timetables/whole_map/catalogue.json`: 784 trains, each one way, for the planner to time
(597 for the first day; the rest were added on 27 December 2026 for the next timetable). The form is the one in the shared rules, with three
fields added for information: `engine`, `runs` and `worth`; an engine running alone has `light: true`, the others lack that field.

| file (tools/timetables/whole_map) | what |
|---|---|
| `trains.txt` | the expresses, a pair a line: edit this |
| `locals.txt` | the stopping trains, one a line: edit this |
| `halts.txt` | the halts read for 117 real trains |
| `engines.txt` | the engine or unit of a train, now, past or made up, with its source |
| `runs.txt` | days of the week and season of the real trains |
| `worth.py`, `worth.txt` | the order of worth of the added trains |
| `make_catalogue.py` | makes `catalogue.json` (a second); our own stopping trains stand in its `OWN` list |
| `check_catalogue.py` | checks it, the made-up trains by their own rule too, and prints the tables below (a second); `--legs` lists slack and tight stretches |
| `railway.py` | stations, single track, portals and running times, read from the game's data |

## What is in it
- 26 Vande Bharat, 214 superfast, 258 mail and express, 280 stopping trains, 6 engines alone.
- 147 `must`, 481 `want`, 156 `spare`: 628 trains without the spare ones.
- **Published 414, pattern 126, invented 244.**
  - published: a real train at the times read for it;
  - pattern: a real train moved (another uses its path on other days), joined to another or run on to a depot;
  - invented: no such train. 166 stopping trains, 14 Vande Bharats, 58 other expresses, 6 engines alone.
- All real trains found for the lines are there, daily, weekly and of the season, except those under "Left out". The list is
  much fuller than any one real day: a weekly train simply runs that day.

## Sources, read 26 December 2026 (the added trains also on 27 December)
- etrain.info, the lists `trains/<from>-to-<to>`, mostly both ways, for: Alappuzha, Ernakulam (Jn and Town), Kottayam, Kollam,
  Kayamkulam, Thiruvananthapuram, Nagercoil, Thrissur, Guruvayur, Shoranur, Nilambur, Kozhikode, Palakkad, Coimbatore,
  Pollachi, Palani, Dindigul, Karur, Tiruchchirappalli, Madurai, Virudhunagar, Manamadurai, Tuticorin, Tirunelveli,
  Tiruchendur and Tenkasi, each with its neighbours.
- etrain.info, `train/<name>-<number>/schedule`: the halts of the trains in `halts.txt`.
- erail.in, Madurai to Tirunelveli: a second look at one stretch.
- indiarailinfo.com refused automated reading and was left alone.

How far to trust it:
- 1,404 times of the published rows were compared by script with the pages read. All were found (two of 66325 stand in
  its own timetable page, not in the lists).
- 198 published times of the added rows were compared in the same way: all found.
- 538 times in all rows were **not** read: `sources.worked_out` names them by train and station. Most are a departure put a
  usual stand after the arrival that was read. A few are later than the real one because the game's line is slower.
- Times at portals are always worked out from the nearest station.
- Halts were read one way; the return is taken to call at the same places. Trains not in `halts.txt` call as their class does.
- The pages are a third party's copy of the railway's timetable, not the railway's own.

## Engines, read 27 December 2026
Sources: photographs with date, place and train on railpictures.net, Wikipedia's articles on the trains and sheds, news pages. `now` means the
article gives it as today's engine or a report of 2024 to 2026 shows it; `past` gives the last year it was found; `invented` has no source for that train.
- **Most "past" entries rest on one photograph each**: the engine was on that train that day. That it was the usual one is not shown.
- The game has the WDM-3A but not the WDG-3A, the WDP-4D but not the WDP-3A. Where the photograph shows a WDG-3A, the WDM-3A stands in and the
  entry says so. 22655/6 (Ernakulam - Nizamuddin), seen with a WDP-3A in 2016, stayed a WAP-7.
- Wires: the Konkan line throughout since 28 March 2022, Podanur - Pollachi - Dindigul since September 2022, electric engines to Nilambur since
  1 January 2025. Diesels on these trains are the recent past, not today.
- No report of another engine, so left a WAP-7: 16336, 16312, 20159, 22655, 19260, 16708, 16621 and their returns, and twelve pairs that were thought to have
  a WAP-4 (18502, 18568, 16528, 16566, 11022, 16354, 16787, 17616, 16734, 17070, 16367, 16352).
- DEMUs: none runs on these lines today. One of three coaches ran between Ernakulam and Harbour Terminus until 2018. All DEMU rows are made up.
- Vistadome: the first of Kerala is on 16327 and 16328, since 22 October 2026, one coach, Thursday to Sunday, announced until mid January 2027.

Trains of each kind: lhb 202, icf 156, memu3 137, lhb_wap4 36, icf_wdm3a 32, icf_wdm3d 23, demu 20, lhb_wdp4d 14, vb8 14, vb16 10, ab2 10, lhb_wdp4b 10, lhb_wap5 10, humsafar 8, antyodaya 8, lhb_vista 6, garibrath 4, lhb_wdp4 4, tejas 4, ddeck 4. The checker wants four at least of each but `emu`, which is too wide for these lines.

| trains | kind | when | source | what it shows |
|---|---|---|---|---|
| 16302 16301 | lhb_wap4 | now | [link](https://en.wikipedia.org/wiki/Venad_Express) | A WAP-7 or a WAP-4 of Royapuram or Erode, says its article; seen with a WAP-4 in February 2018 |
| 16650 16649 | lhb_wap4 | now | [link](https://en.wikipedia.org/wiki/Parasuram_Express) | An Arakkonam WAP-4 all the way; LHB coaches since 23 September 2026 |
| 12617 12618 | lhb_wap4 | now | [link](https://en.wikipedia.org/wiki/Mangala_Lakshadweep_Express) | A WAP-7 or a WAP-4 of Royapuram or Erode; WAP-4s photographed at Shoranur in December 2019 and January 2020, a WDP-4D at Kannur in July 2015 |
| 19567 19568 | lhb_wap4 | now | [link](https://en.wikipedia.org/wiki/Vivek_Express) | The article gives WAP-4, WAP-5 and WAP-7 for the Vivek Expresses together, not for this one alone |
| 16791 16792 | lhb_wap4 | past, 2022 | [link](https://www.railpictures.net/photo/802082) | WAP-4 at Palakkad in May 2022; the article on the train shows one too and gives LHB coaches |
| 16525 16526 | lhb_wap4 | past, 2018 | [link](https://www.railpictures.net/photo/649786) | WAP-4 at Kollam in February 2018; a WAP-7 of Krishnarajapuram since |
| 16382 16381 | lhb_wap4 | past, 2019 | [link](https://www.railpictures.net/photo/721115) | WAP-4 at Shoranur in December 2019, when it still ran to Mumbai; a WAP-7 since |
| 16316 16315 | lhb_wap4 | past, 2018 | [link](https://www.railpictures.net/photo/662512) | WAP-4 at Kollam in February 2018, as the Bengaluru - Kochuveli Express; a WAP-7 by 2021 |
| 16127 16128 | lhb_wap4 | past, 2023 | [link](https://www.railpictures.net/photo/838667) | An Arakkonam WAP-4 below Nagercoil in August 2023 |
| 17235 17236 | lhb_wap4 | past, 2023 | [link](https://www.railpictures.net/photo/838801) | An Erode WAP-4 near Nagercoil in August 2023 |
| 22627 22628 | lhb_wap4 | past, 2024 | [link](https://www.railpictures.net/photo/857371) | An Erode WAP-4 near Nagercoil in April 2024 |
| 12643 12644 | lhb_wap4 | past, 2022 | [link](https://www.railpictures.net/photo/819068) | WAP-4 at Thiruvananthapuram in October 2022 |
| 22648 22647 | lhb_wap4 | past, 2022 | [link](https://www.railpictures.net/photo/813306) | WAP-4 at Thiruvananthapuram in September 2022 |
| 12082 12081 | lhb_wap4 | past, 2023 | [link](https://www.railpictures.net/photo/822472) | WAP-4 at Thiruvananthapuram in January 2023; a WAP-7 in 2025 |
| 22641 22642 | lhb_wap4 | past, 2020 | [link](https://www.railpictures.net/photo/727767) | WAP-4 at Thrissur in February 2020 |
| 16347 16348 | lhb_wap4 | invented | [link](https://en.wikipedia.org/wiki/Diesel_Loco_Shed,_Erode) | No report of this train found; Erode still had 86 WAP-4s in November 2026 and they work the trains of this line |
| 16159 16160 | lhb_wap4 | invented | [link](https://en.wikipedia.org/wiki/Electric_Loco_Shed,_Arakkonam) | No report of this train found; Arakkonam still had 83 WAP-4s or more in October 2026 |
| 16779 16780 | lhb_wap4 | invented | [link](https://en.wikipedia.org/wiki/Electric_Loco_Shed,_Arakkonam) | No report of this train found; Arakkonam still had 83 WAP-4s or more in October 2026 |
| 16346 16345 | lhb_wap5 | now | [link](https://en.wikipedia.org/wiki/Netravati_Express) | A Vadodara WAP-5 since the wires were finished on 30 March 2022 (WAP-7s of Royapuram and Erode too); a WDP-4D as late as March 2020 |
| 12431 12432 | lhb_wap5 | now | [link](https://en.wikipedia.org/wiki/Thiruvananthapuram_Rajdhani_Express) | A WAP-7 or a WAP-5 of Ghaziabad, Tuglakabad or Vadodara; a WAP-5 photographed in August 2019, WDP-4Ds until September 2022 |
| 19577 19578 | lhb_wap5 | now | [link](https://en.wikipedia.org/wiki/Tirunelveli%E2%80%93Jamnagar_Express) | A Vadodara WAP-5 or WAP-7; WDP-4Ds in 2015 and 2016, WDM-3As and 3Ds in 2018 and 2019 |
| 20909 20910 | lhb_wap5 | past, 2024 | [link](https://www.railpictures.net/photo/855472) | WAP-5 near Kollam in April 2024 |
| 22632 22631 | lhb_wap5 | past, 2017 | [link](https://www.railpictures.net/photo/644610) | WAP-5 at Chennai in August 2017 |
| 22114 22113 | lhb_wdp4d | past, 2019 | [link](https://www.railpictures.net/photo/684537) | WDP-4D at Ernakulam in January 2019 as 22113 |
| 22653 22654 | lhb_wdp4d | past, 2019 | [link](https://www.railpictures.net/photo/684536) | WDP-4D at Kottayam in January 2019 |
| 12217 12218 | lhb_wdp4d | past, 2019 | [link](https://www.railpictures.net/photo/683370) | WDP-4D at Ernakulam in January 2019 as 12218 |
| 10216 10215 | lhb_wdp4d | past, 2020 | [link](https://www.railpictures.net/photo/728099) | WDP-4D at Shoranur in February 2020; a WAP-7 today |
| 11098 11097 | lhb_wdp4d | now | [link](https://en.wikipedia.org/wiki/Poorna_Express) | The article still gives a WDP-4D of Pune, with LHB coaches since July 2025, though the whole line has wires: to be taken with care |
| 16334 16333 | lhb_wdp4b | past, 2022 | [link](https://www.railpictures.net/photo/821944) | WDP-4B in Goa in December 2022 and a WDP-4D in January 2023; a WAP-4 or WAP-7 of Erode today |
| 22633 22634 | lhb_wdp4b | past, 2019 | [link](https://www.railpictures.net/photo/718026) | WDP-4B at Kollam in November 2019 |
| 12977 12978 | lhb_wdp4 | past, 2018 | [link](https://www.railpictures.net/photo/650255) | WDP-4 at Chiplun in January 2018, and a WDP-4B as late as December 2022; WAP-5 and WAP-7 today |
| 22476 22475 | lhb_wdp4 | past, 2019 | [link](https://www.railpictures.net/photo/804331) | WDP-4 in Goa in December 2019 |
| 22149 22150 | icf_wdm3a | past, 2020 | [link](https://www.railpictures.net/photo/727552) | WDM-3A at Shoranur in February 2020 |
| 16338 16337 | icf_wdm3a | past | [link](https://en.wikipedia.org/wiki/Ernakulam%E2%80%93Okha_Express) | Two Ernakulam WDM-3As with ICF coaches before the wires; WAP-7 and LHB coaches today |
| 20931 20932 | icf_wdm3d | past, 2019 | [link](https://www.railpictures.net/photo/689598) | WDM-3D at Mararikulam in January 2019, then numbered 19332; a WAP-7 since 2022 |
| 12483 12484 | icf_wdm3d | past, 2018 | [link](https://www.railpictures.net/photo/675203) | WDM-3D at Mararikulam in October 2018; LHB coaches from June 2019, a WAP-7 in 2023 |
| 12283 12284 | lhb_wdp4b | past, 2019 | [link](https://www.railpictures.net/photo/688816) | WDP-4B at Kalamassery in February 2019; a WAP-7 of Erode or Royapuram today |
| 22630 22629 | lhb_wdp4b | past, 2023 | [link](https://www.railpictures.net/photo/821749) | WDP-4B near Bhatkal in January 2023, as the Dadar - Tirunelveli Express |
| 16378 16377 | lhb_wdp4d | past, 2022 | [link](https://www.railpictures.net/photo/802023) | WDP-4Ds of Krishnarajapuram from 2015 to May 2022, then numbered 12677 and 12678 |
| 18190 18189 | lhb_wdp4b | past | [link](https://en.wikipedia.org/wiki/Tatanagar%E2%80%93Ernakulam_Express) | A WDM-3A or a WDP-4B earlier, says its article without a date; a Tatanagar WAP-7 today |
| 16236 16235 | lhb_wdp4d | past | [link](https://en.wikipedia.org/wiki/Mysore%E2%80%93Tuticorin_Express) | A WDP-4D earlier, says its article without a date; electric today |
| 16327 16328 | lhb_vista | now | [link](https://www.onmanorama.com/travel/travel-news/2026/10/22/madurai-guruvayur-express-kerala-vistadome-coach.html) | Kerala's first Vistadome coach, one on this very train from 22 October 2026 until mid-January, Thursday to Sunday; a WDP-4D on it at Sengottai in July 2025 (railpictures.net 888085). Its other coaches are ICF |
| 16362 16361 | icf_wdm3d | past, 2025 | [link](https://www.railpictures.net/photo/876868) | WDM-3D at Kottayam in January 2025 |
| 16729 16730 | icf_wdm3a | past, 2022 | [link](https://www.railpictures.net/photo/796862) | WDM-3A near Kollam in February 2022 |
| 16101 16102 | icf_wdm3a | past, 2022 | [link](https://www.railpictures.net/photo/808964) | WDG-3A near Kollam in July 2022, the goods sister of the WDM-3A, which stands for it here |
| 56705 56706 | icf_wdm3d | past, 2018 | [link](https://www.railpictures.net/photo/653553) | WDM-3D near Nagercoil in March 2018, as the Punalur - Kanniyakumari passenger |
| 16343 16344 | icf_wdm3a | past, 2019 | [link](https://www.railpictures.net/photo/693231) | WDM-3A at Palakkad in April 2019; WAP-7 to Palakkad today; LHB coaches ordered in autumn 2026 |
| 22652 22651 | icf_wdm3d | past, 2022 | [link](https://www.railpictures.net/photo/802853) | WDM-3D at Palakkad in May 2022; an Arakkonam WAP-4 since, with ICF coaches still |
| 16731 16732 | icf_wdm3a | past, 2021 | [link](https://en.wikipedia.org/wiki/Palakkad%E2%80%93Pollachi_line) | The article on the line gives the WDM-3A for 2016 to 2021, not train by train |
| 16722 16721 | icf_wdm3d | past, 2022 | [link](https://en.wikipedia.org/wiki/Coimbatore%E2%80%93Pollachi_line) | The article on the line gives the WDM-3 family, not train by train |
| 16765 16766 | icf_wdm3a | past, 2022 | [link](https://en.wikipedia.org/wiki/Coimbatore%E2%80%93Pollachi_line) | The article on the line gives the WDM-3 family, not train by train |
| X-CBETCN X-TCNCBE | icf_wdm3a | past, 2021 | [link](https://en.wikipedia.org/wiki/Palakkad%E2%80%93Pollachi_line) | As the passengers of the line until its wires; the train itself is ours |
| 16349 16350 | icf_wdm3d | past, 2024 | [link](https://www.railpictures.net/photo/535324) | WDM-3D at Nilambur in June 2015, a WDG-3A in July 2022; electric since 1 January 2025 |
| 16326 16325 | icf_wdm3d | past, 2024 | [link](https://www.railpictures.net/photo/691934) | WDM-3D at Thrissur in March 2019, a WDG-3A on the branch in July 2022; electric since 1 January 2025 |
| 56607 56608 | icf_wdm3a | past, 2024 | [link](https://en.wikipedia.org/wiki/Nilambur%E2%80%93Shoranur_line) | The line's engines were WDM-3A, WDM-3D, WDG-3A and WDP-4D; a WDG-3A on the Palakkad passenger in July 2018 |
| 56323 56322 | icf_wdm3a | past, 2024 | [link](https://www.railpictures.net/photo/808850) | WDM-3A on a Nilambur - Shoranur train in July 2022 |
| 56609 56610 | icf_wdm3a | past, 2024 | [link](https://en.wikipedia.org/wiki/Nilambur%E2%80%93Shoranur_line) | The line's engines were WDM-3A, WDM-3D, WDG-3A and WDP-4D |
| 56611 56612 | icf_wdm3d | past, 2024 | [link](https://en.wikipedia.org/wiki/Nilambur%E2%80%93Shoranur_line) | The line's engines were WDM-3A, WDM-3D, WDG-3A and WDP-4D |
| 56613 56614 | icf_wdm3a | past, 2024 | [link](https://www.railpictures.net/photo/678853) | WDG-3A on 56613 in December 2017; the WDM-3A stands for it here |
| 16366 56311 | icf_wdm3d | past, 2017 | [link](https://www.railpictures.net/photo/627900) | WDM-3D at Thiruvananthapuram in August 2017, on the Nagercoil - Kottayam passenger |
| 56101 | icf_wdm3d | past, 2018 | [link](https://www.railpictures.net/photo/646452) | Brings the rake of 16366; WDM-3D near Nagercoil in January 2018 on a passenger from Thiruvananthapuram |
| 56005 56006 | icf_wdm3a | past, 2019 | [link](https://www.railpictures.net/photo/684660) | WDG-3A at Kottayam in January 2019 on the Ernakulam - Kottayam passenger; the WDM-3A stands for it here |
| 56603 56604 | icf_wdm3d | past, 2019 | [link](https://www.railpictures.net/photo/686486) | WDM-3D at Palakkad in February 2019 on the Shoranur - Coimbatore passenger |
| 56601 56602 | icf_wdm3a | past, 2019 | [link](https://www.railpictures.net/photo/686588) | WDM-3A at Shoranur in February 2019 on the Kozhikode - Thrissur passenger |
| 56741 56736 | icf_wdm3a | past, 2022 | [link](https://www.railpictures.net/photo/817588) | WDG-3A at Tirunelveli in November 2022, WDP-4D in September 2023, WAP-4 since 2025; the WDM-3A stands for the first |
| 56743 56738 | icf_wdm3a | past, 2022 | [link](https://www.railpictures.net/photo/811923) | WDG-3A at Tirunelveli in September 2022; the WDM-3A stands for it here |
| X-VISNIL X-VISQLN X-VISPLNI X-VISCBE | lhb_vista | invented | [link](https://www.onmanorama.com/news/kerala/2026/10/26/immense-potential-for-vistadome-tourism-but-shorter-platforms-pose-a-bottleneck.html) | No such train: more Vistadome coaches are asked for, on the line of Punalur; the WDP-4D is the game's engine for the coach |
| 56316 56315 | demu | invented | [link](https://www.deccanchronicle.com/nation/current-affairs/251018/kerala-loses-its-only-demu-rake-to-tn.html) | Passengers asked for the idle DEMU of Ernakulam on Thrissur - Guruvayur in 2018; it went to Tamil Nadu instead |
| 56115 56116 | demu | invented | [link](https://www.deccanchronicle.com/nation/current-affairs/251018/kerala-loses-its-only-demu-rake-to-tn.html) | Passengers asked for the idle DEMU of Ernakulam on Thrissur - Guruvayur in 2018; it went to Tamil Nadu instead |
| 56711 56712 | demu | invented | [link](https://www.platform7.in/2022/05/virudhunagar-to-manamadurai-demu.html) | As the DEMU of Tiruchirappalli that ran Virudhunagar - Manamadurai - Karaikudi in January 2022 |
| 56713 56714 | demu | invented | [link](https://www.platform7.in/2022/05/virudhunagar-to-manamadurai-demu.html) | As the DEMU of Tiruchirappalli that ran Virudhunagar - Manamadurai - Karaikudi in January 2022 |
| own:NCJ TEN | demu | invented | [link](https://www.platform7.in/2022/05/virudhunagar-to-manamadurai-demu.html) | Our own trains; a DEMU of the kind Tiruchirappalli keeps for the small lines of Tamil Nadu |
| D-UDAYPGT D-UDAYSBC | ddeck | invented | [link](https://www.onmanorama.com/travel/travel-news/2024/04/17/kerala-first-double-decker-train-trial-succeeds-pollachi-palakkad-route.html) | The extension was tried on 17 April 2024 and not started; the real Uday Express has a WAP-7, the game's double-decker a WDP-4B |
| D-MASMDU D-MDUMAS | ddeck | invented | - | No such train; the game's double-decker has a WDP-4B |
| T-MAQCBE T-CBEMAQ | tejas | invented | [link](https://onmanorama.com/travel/travel-news/2020/03/02/kerala-first-tejas-express-mangaluru-coimbatore.html) | A real plan of 2020, never started; the game's Tejas has a WAP-5 |

### WAG-9 and WAG-12B
Approved by the user on 27 December 2026. The kinds `icf_wag9`, `wag9` and `wag12` are made on next/tt4-game; without that branch the game refuses these rows.
- **16321, 16322** (Nagercoil - Coimbatore by Karur) have a WAG-9 and ICF coaches: a WAG-9H had this train at Thovalai on 16 August 2023
  ([photo](https://www.railpictures.net/photo/838666)). One day's engine, not a roster.
- **B-MDUNZM, B-NZMMDU**, made up: a Bharat Darshan special from Madurai by Nagercoil, Kottayam and Palakkad to the north, as the one of 2011 went; a WAG-9 had such a
  special at Kazhakuttam on 14 November 2019 ([photo](https://www.railpictures.net/photo/716282)).
- **Light runs**, made up, by night from yard to yard: `wag12` Ernakulam - Shoranur and Coimbatore - Shoranur and back, `wag9` Madurai - Tirunelveli and back. Class `local`,
  `light: true`, calls at the two ends only. No WAG-12B has been reported on the Southern Railway; its sheds are Nagpur, Saharanpur and Sabarmati. The WAG-9 is at home at Erode (59) and Arakkonam (129).
- Limits: WAG-9 100 km/h, WAG-12B 120. The checker holds light runs to stations where the game keeps an engine; Palakkad and Dindigul have none.
- `lhb_wag9`, also made there, has no train: no source for it on these lines, and it was not part of the approval.
- Tried by the game's side (its report, 27 December 2026; whole map, no other traffic, times moved to after midnight): on all six runs the engine comes out of a yard, leaves on time and is
  stabled at the other end. Alone it needs 71 minutes Ernakulam - Shoranur, 80 to 82 Coimbatore - Shoranur, 96 to 97 Madurai - Tirunelveli; the rows give 120, 135 and 155, room to let others pass.

## More trains, 27 December 2026
121 rows added: **103 real** (100 numbers), **18 made up**. Of the made-up ones 6 are the way back of a real train whose return was not found.
- Made up to fill a kind: the double-decker of Bengaluru carried on to Palakkad (tried on 17 April 2024, never started), a Chennai - Madurai double-decker, the Tejas
  Mangaluru - Coimbatore (planned in March 2020, never started), two pairs with a Vistadome coach.
- Made up for the overtakes: Coimbatore - Nagercoil and back, all day at every station by Kottayam.
- The new MEMU timetable of December 2026 in newspapers: one rake from Kollam to Nilambur in the afternoon (66316 here, with 66320 and 66326 in it) and a new train from Ernakulam at 16:20.
- One train under two numbers, kept once: 07171/07172 became 07173/07174 at the New Year, 07235 became 07237, 07198 became 07200, 07691/07692 follow 07687/07688 in January.
- Coaches of the specials (`icf` or `lhb`) were **not** read: ICF for most of those from Hyderabad and the east coast, LHB for most others, is a guess. So is the engine, a WAP-7.
- Days are those at the map. A season is as the timetable page gives it, most with "till further announcement". 06003/4, 06231, 20615 and 01019 are in the lists only: their own pages were not there.

Order of worth, by pairs (`worth.py`: 3 points for each overtake at the listed times, 1 with a spare train, and 1 for 25 km here; first the pairs a kind needs, then real, then made-up ones):

| place | trains | name | way | days | season | |
|---|---|---|---|---|---|---|
| 1 | B-MDUNZM, B-NZMMDU | Bharat Darshan Special | MDU VPT TEN NJT TVC QLN KTYM ERN TCR PGT @C | made up, made up | - | want |
| 2 | 12698, 12697 | Chennai Weekly Superfast Express | TVC QLN ALLP ERS TCR PGT @C | Sa, Mo | - | spare |
| 3 | 07332, 07331 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Th, Tu | 2026-12-21 to 2027-01-11 | spare |
| 4 | 06556, 06555 | Bengaluru Special | TVCN QLN KTYM ERN TCR PGT @C | Su, Sa | 2026-04-04 to 2027-01-29 | spare |
| 5 | 06231R, 06231 | Mangaluru Special | QLN KTYM ERN TCR SRR CLT @N | made up, Fr | - | spare |
| 6 | 07232, 07231 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Su, Sa | 2026-11-20 to 2027-01-15 | spare |
| 7 | 22659, 22660 | Rishikesh Superfast Express | TVCN QLN ALLP ERS TCR SRR CLT @N | Fr, We | - | want |
| 8 | 07234, 07233 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Sa, Fr | 2026-11-19 to 2027-01-21 | spare |
| 9 | 07194, 07193 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Mo, Mo | 2026-05-24 to 2027-01-23 | spare |
| 10 | 01172, 01171 | Lokmanya Tilak Special | TVCN QLN KTYM ERN TCR SRR CLT @N | Sa, Fr | 2026-12-24 to 2026-12-31 | want |
| 11 | 07238, 07237 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Fr, Th | 2027-01-06 to 2027-01-20 | spare |
| 12 | 07314, 07313 | Hubballi Special | QLN KTYM ERN TCR PGT @C | Mo, Mo | 2026-09-28 to 2027-01-17 | want |
| 13 | 06548, 06547 | Bengaluru Special | TVCN QLN KTYM ERN TCR PGT @C | Th, Th | 2026-09-17 to 2027-01-27 | spare |
| 14 | 06017, 06018 | Bengaluru Special | NCJ TVC QLN ALLP ERS TCR PGT @C | Mo, Tu | 2026-12-28 to 2027-01-04 | spare |
| 15 | 07200, 07199 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Fr, Fr | 2026-12-30 to 2027-01-13 | spare |
| 16 | 06084, 06083 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Tu, Tu | 2026-11-16 to 2027-01-25 | spare |
| 17 | 08540, 08539 | Srikakulam Special | QLN KTYM ERN TCR PGT @C | Tu, Mo | 2026-11-22 to 2027-01-24 | want |
| 18 | 16332, 16331 | Mumbai Express | TVC QLN ALLP ERS TCR PGT @C | Sa, Mo | - | want |
| 19 | 20909, 20910 | Porbandar Superfast Express | TVCN QLN ALLP ERS TCR SRR CLT @N | Su, Sa | - | want |
| 20 | 06118, 06117 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Fr, Fr | 2026-10-01 to 2027-01-21 | spare |
| 21 | 06524, 06523 | Bengaluru Special | TVCN QLN KTYM ERN TCR PGT @C | Tu, Tu | 2026-08-12 to 2027-01-26 | want |
| 22 | 07181, 07180 | Charlapalli Special | QLN KTYM ERN TCR PGT @C | Su, Sa | 2026-11-22 to 2026-12-27 | spare |
| 23 | 22646, 22645 | Ahilyanagari Superfast Express | TVCN QLN ALLP ERS TCR PGT @C | Sa, We | - | spare |
| 24 | 06081, 06082 | Santragachi Special | TVCN QLN KTYM ERN TCR PGT @C | Fr, We | 2026-12-21 to 2026-12-28 | want |
| 25 | 07240, 07239 | Guntur Special | KTYM ERN TCR PGT @C | Tu, Tu | 2026-12-28 to 2027-01-11 | want |
| 26 | 0634, 0634R | Chennai Egmore Special | TVC NCJ TEN VPT MDU DG @TMP | Su, made up | 2006-03-26 to 2006-03-26 | want |
| 27 | 06120, 06119 | Sabarimala Special | QLN KTYM ERN TCR PGT @C | Th, Th | 2026-11-18 to 2027-01-20 | spare |
| 28 | 06266, 06265 | Mangaluru Special | @C PGT SRR CLT @N | Tu, Mo | 2026-12-21 to 2026-12-28 | spare |
| 29 | 16359, 16360 | Patna Express | ERS TCR PGT @C | Mo Tu, Sa Su | - | want |
| 30 | 06019, 06020 | Narasapur Special | @PYM MEJ VPT MDU DG @TMP | Tu, Th | 2026-12-22 to 2027-01-19 | spare |
| 31 | 06240, 06239 | Mysuru Special | TEN VPT MDU DG @KUTR | Tu, Tu | 2025-09-16 to 2025-11-25 | want |
| 32 | 06045, 06046 | Kanniyakumari Special | @TMP DG MDU VPT TEN NCJ @S | Sa, Mo | 2026-12-18 to 2027-01-22 | want |
| 33 | 12283, 12284 | Nizamuddin Duronto Express | ERS TCR SRR CLT @N | Tu, Mo | - | want |
| 34 | 06001, 06002 | Kanniyakumari Special | @TMP DG MDU VPT TEN NCJ @S | Fr, Su | 2026-12-24 to 2026-12-31 | spare |
| 35 | 06567, 06568 | Kannur Special | @C PGT SRR CLT @N | We, We | 2026-12-22 to 2026-12-29 | want |
| 36 | 16855, 16856 | Puducherry Express | @C PGT SRR CLT @N | Fr, Fr | - | spare |
| 37 | 01019R, 01019 | Kanniyakumari Special | @S NCJ TEN VPT MDU DG @KUTR | made up, days not read | - | spare |
| 38 | 07436, 07435 | Kacheguda Special | NCJ TEN VPT MDU DG @TMP | Su, Sa | - | want |
| 39 | 20615R, 20615 | Lokmanya Tilak Superfast Express | NCJ TEN VPT MDU DG @KUTR | made up, days not read | - | spare |
| 40 | 06030, 06029 | Mettupalayam Special | MDU DG PLNI POY PTJ CBE | Mo, Tu | 2026-12-20 to 2026-12-27 | want |
| 41 | 12224, 12223 | Lokmanya Tilak Duronto Express | ERS TCR SRR CLT @N | Su We, We Su | - | want |
| 42 | 06004, 06003 | Velankanni Special | QLN KTYM ERS | Su, Fr | - | spare |
| 43 | 22630T, 22629T | Lokmanya Tilak Superfast Express | TEN VPT MDU DG @KUTR | We, Fr | - | want |
| 44 | 06069, 06070 | Tirunelveli Special | @TMP DG MDU VPT TEN | Fr, Fr | 2026-12-25 to 2027-01-22 | want |
| 45 | 16364, 16363 | Velankanni Express | QLN KTYM ERS | Fr, Th | - | spare |
| 46 | 22630, 22629 | Lokmanya Tilak Superfast Express | CBE PGT SRR CLT @N | We, Fr | - | want |
| 47 | P-RMMCBE, P-CBERMM | Rameswaram Coimbatore Special | @MES MDU DG PLNI POY PTJ CBE | days not read, days not read | - | want |
| 48 | 06109T, 06109U | Thiruvananthapuram Special | QLN TVC | Fr, made up | 2026-12-17 to 2027-01-21 | spare |
| 49 | 07098, 07097 | Hyderabad Special | @N CLT SRR PGT @C | Fr, Th | 2026-06-03 to 2027-01-27 | spare |
| 50 | 22632, 22631 | Anuvrat AC Superfast Express | @TMP DG MDU | Tu, Th | - | want |
| 51 | 06251, 06252 | Mysuru Special | @KUTR DG MDU | Tu, Tu | 2026-12-21 to 2027-01-18 | spare |
| 52 | 06060, 06059 | Bodinayakanur Special | MDU DG @TMP | Su, Su | 2026-12-19 to 2027-01-23 | spare |
| 53 | 06109, 06109R | Thiruvananthapuram Special | @TMP DG MDU | Fr, made up | 2026-12-17 to 2027-01-21 | spare |
| 54 | 16847, 16848 | Sengottai Express | @TMP DG MDU | daily, daily | - | want |
| 55 | 16861, 16862 | Puducherry Express | TEN NCJ @S | Mo, Mo | - | spare |
| 56 | 07687, 07688 | Nanded Special | @TMP DG MDU | Tu, Th | 2026-12-07 to 2027-01-11 | spare |
| 57 | N-ERSKTYM | MEMU | ERS KTYM | days not read | - | want |
| 58 | 56722, 56721 | Passenger | TEN MEJ @PYM | Mo Tu We Th Fr Sa, Mo Tu We Th Fr Sa | - | want |
| 59 | 20683, 20684 | Sengottai Superfast Express | TEN @TYT | Mo We Fr, Mo We Fr | - | spare |
| 60 | X-CBENCJ, X-NCJCBE | Passenger | CBE PGT TCR ERN KTYM KYJ TVC NCJ | made up, made up | - | want |
| 61 | S-TENCAL, S-CALTEN | Tirunelveli Kozhikode Express | TEN VPT MDU DG PLNI POY PGT SRR CLT | made up, made up | - | want |
| 62 | S-NCJKOV, S-KOVNCJ | Nagercoil Coimbatore Intercity Express | NCJ TEN VPT MDU DG PLNI POY PTJ CBE | made up, made up | - | want |
| 63 | S-TVCMAS, S-MASTVC | Thiruvananthapuram Chennai Egmore Humsafar Express | TVC NJT TEN VPT MDU DG @TMP | made up, made up | - | want |
| 64 | T-TENCBE, T-CBETEN | Tirunelveli Coimbatore Tejas Express | TEN VPT MDU DG PLNI POY PTJ CBE | made up, made up | - | want |
| 65 | S-CBETCN, S-TCNCBE | Coimbatore Tiruchendur Express | CBE PTJ POY PLNI DG MDU VPT TEN @PCO | made up, made up | - | want |
| 66 | X-VISNIL, X-VISQLN | Nilambur Vistadome Special | QLN KTYM ERN TCR SRR NIL | made up, made up | - | want |
| 67 | S-NCJCBE, S-CBENCJ | Nagercoil Coimbatore Garib Rath Express | NCJ TEN VPT MDU DG PLNI POY PTJ CBE | made up, made up | - | want |
| 68 | X-TPJNCK, X-NCKTPJ | MEMU | @TMP DG MDU VPT TEN NCJ | made up, made up | - | want |
| 69 | T-MAQCBE, T-CBEMAQ | Tejas Express | @N CLT SRR PGT CBE | made up, made up | - | want |
| 70 | S-NCJMAS, S-MASNCJ | Nagercoil Chennai Garib Rath Express | NCJ TEN VPT MDU DG @TMP | made up, made up | - | want |
| 71 | S-TCNTPJ, S-TPJTCN | Tiruchendur Tiruchirappalli Intercity Express | @PCO TEN VPT MDU DG @TMP | made up, made up | - | want |
| 72 | V-TNMAS, V-MASTN | Vande Bharat | @PYM MEJ VPT MDU DG @TMP | made up, made up | - | want |
| 73 | X-CBEMDV, X-MDVCBE | MEMU | CBE PTJ POY PLNI DG MDU | made up, made up | - | want |
| 74 | S-MDUPLK, S-PLKMDU | Madurai Palakkad Intercity Express | MDU DG PLNI POY PGT | made up, made up | - | want |
| 75 | S-NCJHWH, S-HWHNCJ | Nagercoil Howrah Antyodaya Express | NCJ TEN VPT MDU DG @TMP | made up, made up | - | want |
| 76 | S-RMMCBE, S-CBERMM | Rameswaram Coimbatore Express | @MES MDU DG PLNI POY PTJ CBE | made up, made up | - | want |
| 77 | D-SBCMDU, D-MDUSBC | Madurai Uday Double Decker Express | @C CBE PTJ POY PLNI DG MDU | made up, made up | - | want |
| 78 | X-VISPLNI, X-VISCBE | Palani Hills Vistadome Special | CBE PTJ POY PLNI DG MDU | made up, made up | - | want |
| 79 | D-UDAYPGT, D-UDAYSBC | Uday Double Decker Express | @C CBE PTJ POY PGT | made up, made up | - | want |
| 80 | S-TENKCG, S-KCGTEN | Tirunelveli Kacheguda Humsafar Express | TEN VPT MDU DG @TMP | made up, made up | - | want |
| 81 | S-TCNTBM, S-TBMTCN | Tiruchendur Tambaram Express | @PCO TEN VPT MDU DG @TMP | made up, made up | - | want |
| 82 | S-MTPMDU, S-MDUMTP | Mettupalayam Madurai Intercity Express | CBE PTJ POY PLNI DG MDU | made up, made up | - | want |
| 83 | S-TENSBC, S-SBCTEN | Tirunelveli Bengaluru Garib Rath Express | TEN VPT MDU DG @KUTR | made up, made up | - | want |
| 84 | S-TENMAS, S-MASTEN | Tamirabarani Superfast Express | TEN VPT MDU DG @TMP | made up, made up | - | want |
| 85 | X-TENMDV, X-MDVTEN | MEMU | TEN VPT MDU | made up, made up | - | want |
| 86 | X-CBEPGD, X-PGDCBE | DEMU | CBE PTJ POY PGT | made up, made up | - | want |
| 87 | S-MASPLK, S-PLKMAS | Chennai Egmore Palakkad Express | @TMP DG PLNI POY PGT | made up, made up | - | want |
| 88 | S-TPJPLK, S-PLKTPJ | Tiruchirappalli Palakkad Intercity Express | @TMP DG PLNI POY PGT | made up, made up | - | want |
| 89 | X-MDVTPJ, X-TPJMDV | MEMU | MDU DG @TMP | made up, made up | - | want |
| 90 | D-MASMDU, D-MDUMAS | Madurai Double Decker Express | @TMP DG MDU | made up, made up | - | want |
| 91 | X-NCJTEN, X-TENNCJ | DEMU | NCJ TEN | made up, made up | - | want |
| 92 | S-MDUPDY, S-PDYMDU | Madurai Puducherry Intercity Express | MDU DG @TMP | made up, made up | - | want |
| 93 | X-MDUTPJ, X-TPJMDU | MEMU | MDU DG @TMP | made up, made up | - | want |

### Overtakes
At the listed times 12 trains would be passed ten times or more and 15 would pass ten or more (2 and 11 in the list before). That is geometry, not a plan: the first day's planner made
one such train out of the list before. The best candidates: 16707, 06231, 07113, 16366, 07237, 07193, 07233, 06266, X-CLTNCJ, 22660 to be passed; the Vande Bharats V-MAQMDU, V-SBCTVC, V-CANTEN, V-MDUMAQ,
V-CBETVC, 20632 and 20633, and 12698, 22208, 12626 and 12431 to pass.

### What a made-up train must be
`check_catalogue.py`, `believable()`; stopping trains are free of it, real trains keep their real routes.
- From end to end 300 km for a Vande Bharat, Tejas or superfast, 200 km for a mail or express; 100 km here unless it goes on beyond the map.
- Both ends are places where a real train starts or ends, with a depot or portal here, and there is a return.
- Trains with seats only (Vande Bharat, Tejas, double-decker, Vistadome) run between 05:00 and 23:30 at their real ends; the time beyond the map is taken at 72 km/h. Sleeping cars run by night.
- Speed and distance between calls lie among those of the real trains of the class here, the outermost twentieth left out.

Of the made-up trains of the first day these failed and were changed: V-TVCSBC, V-SBCTVC, V-MAQMAS, V-MASMAQ (at their far ends in the middle of the night) and, by a hair, V-MDUMAQ and V-MAQMDU
(80 km/h). No made-up express was too short.

## The Tamil Nadu side, 27 December 2026
64 more trains, asked for where the lines have room: **7 real ones** of past seasons (07436, 07435, 06240, 06239, 0634 and the Rameswaram - Coimbatore special both ways) and **57 made up**.
No real train of today was found missing on these lines.
- **The real Nagercoil - Coimbatore trains go by Karur and Erode**: 16321/2 by day and 22667/8 by night, read on etrain.info again. Only the weekly 20604/3 (Nagercoil - New Jalpaiguri) goes by
  Palani and Pollachi, besides 16731/2, 16343/4, 16721/2, 16765/6, 16707/8, 16621/2 and 22651/2, which start or end elsewhere.
- Real ones not taken: 06106/06107 (Coimbatore - Dindigul, February 2025) and 06722/06721 (Madurai - Palani, February 2025) end where the map has no depot; 16617/8 (Rameswaram -
  Coimbatore) goes by Manamadurai, Tiruchirappalli and Erode; the link train Tuticorin - Coimbatore of 2011 to 2020 joined the night train at Maniyachchi.
- At their times trains the same way are 35 minutes or more apart at Palani, where one is new. Times are the game's running time and 36 to 53% (Vande Bharat 15%, Tejas and double-decker 42%, stopping
  trains 10%), which gives the pace of real trains of their class.
- An `Intercity` has seats only, whatever its coaches: by day, and 550 km at most, about as the real ones. The other rules stand as above.
- None touches Ernakulam or the Alappuzha line; two pairs use Eraniel - Kuzhiturai.
- Sources, read 27 December 2026: totaltraininfo.com (07435, 07436), dtnext.in (06239/40, 06106/7, the proposals of 2019 and 2025), oneindia.com (0634), covaipost.com (the special of January 2020). The times of
  the night train proposed for Rameswaram in 2019, 06721/06722 and the proposals of 2018 were seen in search results only.

| trains | name | stock | first and last times on the map | the real way |
|---|---|---|---|---|
| **Nagercoil, Tirunelveli and Tiruchendur - Coimbatore by Madurai, Palani and Pollachi** | | | | |
| S-NCJCBE, S-CBENCJ | Nagercoil Coimbatore Garib Rath Express | garibrath | NCJ 20:30 - CBE 04:34; CBE 21:35 - NCJ 05:39 | No such train. The real night train Nagercoil - Coimbatore (22667, 22668) goes by Karur and Erode; only the weekly 20604 takes this way |
| S-CBETCN, S-TCNCBE | Coimbatore Tiruchendur Express | lhb_wdp4 | CBE 23:45 - TEN 06:08; TEN 02:51 - CBE 09:15 | No such train now. A train to Tiruchendur by Pollachi, Palani and Madurai ran before the epidemic and was asked for again in 2022; the real 16731, 16732 starts at Palakkad |
| T-TENCBE, T-CBETEN | Tirunelveli Coimbatore Tejas Express | tejas | TEN 05:55 - CBE 12:10; CBE 12:59 - TEN 19:14 | No such train. Coimbatore asked in 2018 for a fast day train to Tirunelveli and back with an air-conditioned chair car (covaipost.com, 26 November 2018); the real day train (16321, 16322) goes by Karur and Erode |
| S-NCJKOV, S-KOVNCJ | Nagercoil Coimbatore Intercity Express | icf_wdm3d | NCJ 09:49 - CBE 17:45; CBE 10:55 - NCJ 18:50 | No such train. The real day train Nagercoil - Coimbatore (16321, 16322) goes by Karur and Erode |
| **Madurai - Coimbatore, Mettupalayam and Palakkad** | | | | |
| D-SBCMDU, D-MDUSBC | Madurai Uday Double Decker Express | ddeck | CBE 11:29 - MDU 15:29; MDU 10:05 - CBE 14:05 | No such train. The real Uday Express (22665, 22666) ends at Coimbatore; Pollachi asked for it to be carried on to Palani, here it goes on to Madurai |
| S-MTPMDU, S-MDUMTP | Mettupalayam Madurai Intercity Express | icf_wdm3a | CBE 12:15 - MDU 16:19; MDU 12:50 - CBE 16:55 | Proposed in 2018 to run by day with the coaches of the Nilgiri Express, never started. It would start at Mettupalayam, 36 km beyond Coimbatore; its rake starts at Coimbatore here. The real train this way is 16721, 16722 |
| S-MDUPLK, S-PLKMDU | Madurai Palakkad Intercity Express | lhb_wap5 | MDU 09:05 - PGT 13:17; PGT 13:37 - MDU 17:49 | No such train. Real trains take this way: 16731, 16732 from Tiruchendur and 16343, 16344 from Rameswaram |
| S-TENCAL, S-CALTEN | Tirunelveli Kozhikode Express | lhb_wdp4 | TEN 20:36 - CLT 05:54; CLT 22:20 - TEN 07:38 | No such train. The real 16707, 16708 (Mangaluru - Tirunelveli) and 16621, 16622 (Rameswaram - Mangaluru) take this way once a week each |
| **From beyond the map to Coimbatore and Palakkad by Palani** | | | | |
| P-RMMCBE, P-CBERMM | Rameswaram Coimbatore Special | icf | MDU 12:14 - CBE 16:15; CBE 10:15 - MDU 14:15 | A real special of January 2020, by this way (from Rameswaram on the 15th and 17th at 08:30, Coimbatore 17:30; from Coimbatore on the 14th and 16th at 09:45, Rameswaram 18:45): covaipost.com, 10 January 2020. Its number and the times between were not read, so the times here are worked out. The real 16617, 16618 goes by Erode, Tiruchirappalli and Manamadurai |
| S-RMMCBE, S-CBERMM | Rameswaram Coimbatore Express | lhb_wap4 | MDU 03:24 - CBE 07:25; CBE 22:25 - MDU 02:25 | Proposed by the Salem division in 2019 as a daily night train by this way, Rameswaram 22:30, Palani 05:25, Coimbatore 08:00 (times seen in a search result only); not started. The real 16617, 16618 goes by Erode, Tiruchirappalli and Manamadurai |
| S-MASPLK, S-PLKMAS | Chennai Egmore Palakkad Express | lhb | DG 06:56 - PGT 10:18; PGT 17:41 - DG 21:03 | No such train. The real 22651, 22652 (Chennai Central - Palakkad) takes the Palani line too, but by Salem and Karur |
| S-TPJPLK, S-PLKTPJ | Tiruchirappalli Palakkad Intercity Express | icf_wdm3d | DG 07:43 - PGT 10:52; PGT 16:37 - DG 19:46 | No such train this way: the real 16843, 16844 (Tiruchirappalli - Palakkad) goes by Karur, Erode and Coimbatore |
| **The south to Chennai, Bengaluru and beyond by the edge at Dindigul: real ones of past seasons** | | | | |
| 07436, 07435 | Kacheguda Special | icf | NCJ 00:30 - DG 05:25; DG 16:45 - NCJ 22:30 | A real weekly special of past seasons: from Nagercoil on Sundays, to Nagercoil on Saturdays; the page read, of 25 March 2025, gives its times and calls it cancelled |
| 06240, 06239 | Mysuru Special | lhb | TEN 15:10 - DG 17:53; DG 08:27 - TEN 11:10 | A real weekly special of 15 September to 25 November 2025, by Salem, Namakkal and Karur; only its times at Tirunelveli were read |
| **The same, made up** | | | | |
| S-NCJMAS, S-MASNCJ | Nagercoil Chennai Garib Rath Express | garibrath | NCJ 21:35 - DG 02:25; DG 05:20 - NCJ 10:10 | No such train; the real night trains to Chennai Egmore take this way |
| S-TENMAS, S-MASTEN | Tamirabarani Superfast Express | lhb_wap5 | TEN 01:51 - DG 05:25; DG 22:15 - TEN 01:49 | No such train; the real trains Tirunelveli - Chennai Egmore take this way |
| S-TCNTBM, S-TBMTCN | Tiruchendur Tambaram Express | lhb_wap4 | TEN 23:45 - DG 03:10; DG 04:35 - TEN 08:00 | No such train; the real Chendur Express (20605, 20606) takes this way |
| V-TNMAS, V-MASTN | Vande Bharat | vb8 | MEJ 13:08 - DG 15:25; DG 11:55 - MEJ 14:12 | No such train; the real Pearl City Express (12693, 12694) takes this way |
| S-MDUPDY, S-PDYMDU | Madurai Puducherry Intercity Express | lhb_wap5 | MDU 11:56 - DG 13:00; DG 10:25 - MDU 11:29 | No such train. The real Puducherry - Kanniyakumari train (16861, 16862) leaves this way at Tiruchirappalli and goes by Manamadurai to Virudhunagar |
| S-TCNTPJ, S-TPJTCN | Tiruchendur Tiruchirappalli Intercity Express | icf_wdm3d | TEN 12:05 - DG 15:40; DG 07:45 - TEN 11:20 | No such train; the real Intercity from Thiruvananthapuram (22627, 22628) takes this way |
| S-TENSBC, S-SBCTEN | Tirunelveli Bengaluru Garib Rath Express | garibrath | TEN 22:36 - DG 02:10; DG 02:20 - TEN 05:54 | No such train; the real Nagercoil - Bengaluru trains (17235, 17236) go by Karur and Salem too |
| S-TENKCG, S-KCGTEN | Tirunelveli Kacheguda Humsafar Express | humsafar | TEN 11:31 - DG 15:05; DG 08:40 - TEN 12:14 | No such train; the real weekly trains Nagercoil - Kacheguda and Charlapalli take this way |
| S-NCJHWH, S-HWHNCJ | Nagercoil Howrah Antyodaya Express | antyodaya | NCJ 09:30 - DG 14:20; DG 12:35 - NCJ 17:25 | No such train; the real weekly Kanniyakumari - Howrah train (12665, 12666) takes this way |
| **Thiruvananthapuram - Chennai Egmore by Nagercoil: few, the line Eraniel - Kuzhiturai is full** | | | | |
| 0634, 0634R | Chennai Egmore Special | icf_wdm3a | TVC 12:00 - DG 18:22; DG 00:25 - TVC 06:35 | A real special of 26 March 2006, one way only: Thiruvananthapuram 12:00, Chennai Egmore 04:30, with these stops (oneindia.com, 23 March 2006); the times between were not given, and its way back is made up |
| S-TVCMAS, S-MASTVC | Thiruvananthapuram Chennai Egmore Humsafar Express | humsafar | TVC 21:46 - DG 03:50; DG 23:20 - TVC 05:24 | No such train. Real ones take this way: 16127, 16128 from Guruvayur, 20635, 20636 from Kollam and 16121, 16122 to Tambaram |
| **Stopping trains on the lines by Pollachi and Palani** | | | | |
| X-CBEMDV, X-MDVCBE | MEMU | memu3 | CBE 03:59 - MDU 08:06; MDU 14:33 - CBE 18:40 | A second stopping train of the Pollachi line; Coimbatore's passengers asked in 2025 for the special Coimbatore - Dindigul to run to Madurai every day. A real one ran Coimbatore 09:35 - Dindigul 13:10 and back at 14:00 in February 2025 (06106, 06107) |
| X-CBEPGD, X-PGDCBE | DEMU | demu | CBE 12:35 - PGT 14:40; PGT 07:00 - CBE 09:05 | Coimbatore to Palakkad by Pollachi at every station, in the hours without a stopping train |
| **Stopping trains Nagercoil - Tirunelveli - Madurai - Dindigul** | | | | |
| X-TPJNCK, X-NCKTPJ | MEMU | memu3 | DG 05:10 - NCJ 10:22; NCJ 12:10 - DG 17:22 | No such train; the south asked for the stopping trains of Dindigul and Madurai to run on to Nagercoil |
| X-TENMDV, X-MDVTEN | MEMU | memu3 | TEN 14:25 - MDU 17:05; MDU 13:05 - TEN 15:45 | No such train; fills the thin hours at midday |
| X-MDUTPJ, X-TPJMDU | MEMU | memu3 | MDU 12:40 - DG 13:50; DG 12:00 - MDU 13:10 | No such train; fills the thin hours at midday |
| X-MDVTPJ, X-TPJMDV | MEMU | memu3 | MDU 04:40 - DG 05:50; DG 08:25 - MDU 09:35 | No such train; the first stopping train of the morning to Tiruchirappalli |
| X-NCJTEN, X-TENNCJ | DEMU | demu | NCJ 09:50 - TEN 11:10; TEN 12:55 - NCJ 14:15 | No such train; fills the thin hours at midday |

## Decisions
- **Several real trains share one path on different days.** One keeps its published time, the others are moved 10 to 60
  minutes ("pattern"), or are `spare`.
- **Real lengths.** The Guruvayur, Ananthapuri, Punalur and Tiruchchirappalli trains run through between Kerala and line A;
  the present day ended or lost them at Nagercoil. The Amritha runs by Palani to Rameswaram.
- **Vande Bharats**: 6 real pairs, 6 invented in their manner (Madurai - Mangaluru, Tirunelveli - Kannur, Thiruvananthapuram -
  Bengaluru, Thiruvananthapuram - Coimbatore, Mangaluru - Chennai, Coimbatore - Nagercoil).
- **Very long stopping trains**: Kozhikode - Nagercoil, Coimbatore - Kollam by night, Shoranur - Kollam, Coimbatore - Palakkad -
  Palani - Madurai - Tiruchendur, Tuticorin - Tiruchchirappalli, Thiruvananthapuram - Madurai, Nagercoil - Tiruchchirappalli.
- **No depot at Palakkad, Pollachi, Dindigul, Palakkad Town.** Real stopping trains that end there were joined up or run on
  (56113, 66623, 66605, 66606, 66609, 66610, 56717, 56718). Three rakes still stand overnight at Palakkad and four at Kottayam.
- **Every place sends out as many rakes of each stock as it takes in.** `pair` is the return working, or the rake's next one.
- Kept ids, in `sources.keep_ids`: K1 = `K1`, V001 = `20634`, M012 = `22504`, M014 = `12257`.

## For the planner
- **Do not hold a train to every published time.** Real timetables carry far more slack than the owner's rules allow (16729
  takes 171 minutes from Tirunelveli to Nagercoil, the game about 60). Keep the time near the middle of the journey and let the ends
  move, further than `move` says if needed. `check_catalogue.py --legs` lists the stretches.
- 12601/2, 12685/6 and 18190 call at Podanur, not Coimbatore. In the game they pass through Coimbatore Junction.
- Halts at the gate stations of the stubs (PCO, TYT, MES, PYM, KUTR) are only given where the real train has them. The
  candidate gave every express one because of a dispatcher fault; if that fault is still there, add them.
- "all" means every station with a platform in use; Tirunettur (TNU) has none.
- Take from the `spare` rows last on the two coast single lines.

## What the single lines can carry
The checker takes each section between two crossing places, the running time of every train over it and 3 minutes for the
crossing. A usual planning limit for mixed traffic on a single line is about 60% of the day (a rule of thumb, not measured here).
- **Ernakulam - Ambalappuzha**: the tightest section is Kumbalam - Turavur, about 14 minutes. 60% is 50 trains. The list has 53
  without spares (64%) and 75 with them (88%): take few of the spare ones here.
- **Thiruvananthapuram - Nagercoil**: Eraniel - Kuzhiturai is tightest. 60% is 52 trains; the list has 66 without spares (75%) and 76
  with them (87%).
- **Ernakulam Town - Ernakulam South** on the Kottayam way is the new one to watch: 102 trains without spares (61%), 142 with them (86%). Not all specials fit on one day.
- **Palakkad/Podanur - Pollachi - Dindigul**: with the new trains 50 between Pollachi and Dindigul (66%; 60% is 44 trains) and 38 between Podanur
  and Pollachi (61%; 60% is 37). The list is a stock to choose from: leave some out.
- **Nilambur**: 18 trains take 53%, with the Vistadome pair. It has no room for more than one pair.
- Guruvayur, Karur, Rameswaram, Tiruchendur, Tenkasi: under half of the day.
The last figure of each line ("meets") counts opposing trains that would be in one section together at the listed times: each needs
a shift of some minutes or a wait. That is the planner's work, and the list does not prove that it comes out.

## How many run at once
At the listed times 179, but those times are padded. With a tenth over the running time: 142 with every row, 114 without the
spare ones (aim: 135 at most). This is an estimate without waits for other trains.

## Left out, or cut short, because the map has no line there
- Kollam - Punalur - Sengottai: 16791/2, 16327/8, 16361/2, 16729/30 and 56705/6 start or end at Kollam.
- Virudhunagar - Sivakasi - Sengottai: 12661/2, 16101/2, 16847/8, 06251/2, 07687/8 and 06109 end at Madurai; 06109 comes back at Kollam as a row of its own. 20681/2 (Silambu)
  touches the map at Virudhunagar only and is out.
- Madurai - Bodinayakkanur: 20601/2 and 06059/60 are spare rows that end at Madurai.
- 56110 and 56114 (Pollachi - Coimbatore) are not rows of their own: Pollachi has no depot. The rakes of 56113 and 66623 go back to
  Coimbatore instead, at other hours. 56771 and 56772 (Madurai - Sengottai) are out: 43 km here, and no rake can stay at Virudhunagar.
- 20683/4 and 16861/2 (by Virudhunagar - Manamadurai) start and end at Tirunelveli. 22629/30 leaves by Karur and comes back by Coimbatore: two rows each way.
Three more stub portals (Kollam east, Virudhunagar west, Madurai west) would give these trains their real ends.

## The tables
```
Trains a day over each corridor, both ways together (vb/sf/mail/local). * = single line
                                   this list              present day (582)      candidate (550)        real, average day      without spare
Kozhikode - Shoranur                158  10/58/71/19       130  10/46/53/21       133  10/36/66/21        64  3/22/34/5         124
Shoranur - Thrissur                 266  14/102/121/29     196  14/82/75/25       213  14/58/116/25      100  5/35/53/7         188
Thrissur - Ernakulam                282  14/102/126/40     211  14/82/80/35       231  14/58/118/41      106  5/35/58/8         202
Ernakulam - Kottayam                179  8/40/94/37        124  8/32/51/33        139  8/32/74/25         66  2/17/34/13        133
Kottayam - Kayamkulam               171  8/40/91/32        120  8/32/50/30        133  8/32/72/21         65  2/17/33/13        127
Ernakulam - Alappuzha *              75  4/34/24/13         63  4/26/20/13         66  4/12/26/24         37  2/10/18/7          53
Alappuzha - Ambalappuzha *           67  4/32/20/11         55  4/24/16/11         58  4/10/20/24         31  2/8/14/7           45
Kayamkulam - Kollam                 230  12/72/111/35      167  12/56/66/33       185  12/42/92/39        89  3/25/46/15        164
Kollam - Thiruvananthapuram         180  12/66/71/31       144  12/56/52/24       194  12/42/96/44        77  3/26/39/9         142
Thiruvananthapuram - Nagercoil *     76  4/16/25/31         61  4/13/19/25         78  4/2/42/30          31  0/7/13/11          66
Shoranur - Palakkad                 214  8/84/98/24        147  8/68/52/19        143  8/42/80/13         81  2/32/38/9         146
Palakkad - Coimbatore               206  8/84/88/26        142  8/68/44/22        136  8/42/78/8          76  2/32/33/9         140
Shoranur - Nilambur *                18  0/0/6/12           15  0/0/4/11           16  0/0/4/12           16  0/0/4/12           18
Thrissur - Guruvayur *               14  0/0/6/8            12  0/0/6/6            14  0/0/4/10           14  0/0/6/8            14
Nagercoil - Tirunelveli             110  8/40/38/24         80  8/26/26/20         37  6/6/19/6           31  2/14/13/2          90
Tirunelveli - Madurai               160  10/56/64/30       104  8/30/42/24         49  6/10/23/10         45  3/21/21/0         144
Madurai - Dindigul                  216  10/82/94/30       130  8/48/52/22         57  6/16/23/12         69  5/32/30/2         182
Palakkad - Pollachi *                28  0/6/14/8           16  0/2/8/6            10  0/2/2/6            10  0/2/5/3            26
Pollachi - Palani *                  50  0/10/34/6          20  0/2/14/4           10  0/2/4/4            10  0/2/8/0            48
Palani - Dindigul *                  50  0/10/34/6          20  0/2/14/4           10  0/2/4/4            10  0/2/8/0            48
Pollachi - Podanur *                 38  0/8/20/10          12  0/0/6/6             8  0/0/2/6             6  0/0/3/3            38

This list by the hour of passing
                                    0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23
Kozhikode - Shoranur                3  4  4  6  8  4  7  6  7 10  7  5  4  6  6  5  7 10 10 10  3  4 13  9
Shoranur - Thrissur                20 15  8  3  5  4 13 13 12 11 11  8 19 10 12 15 13 10  5  8 12 12 16 11
Thrissur - Ernakulam                9 10 12  7  6  9  9 12 16 11 15 12  6 17 15 10 13 17 13 12 12 12 13 14
Ernakulam - Kottayam                7  2  5  8  7  5  6  5  6  9 13  7  6  9  6 12  9 11 12 12  5 10  3  4
Kottayam - Kayamkulam               6  2  2 12  6  8  3  6  6  9 12  6  6  6  9 13  7  8 14 13  8  5  1  3
Ernakulam - Alappuzha *             1  2  2  3  2  3  0  6  5  1  5  5  7  2  7  0  4  2  4  3  4  3  2  2
Alappuzha - Ambalappuzha *          0  0  2  3  4  2  5  2  3  2  3  7  3  7  0  1  4  3  2  5  2  6  0  1
Kayamkulam - Kollam                 0  5  7  5 12 11 11 13  6  8  9 15 13  7 11 12 14 12 16 13 14  8  6  2
Kollam - Thiruvananthapuram         1  2  6  2  6 11  7  8  6  6  9  9  9 11  7  9 10 17 12  9  8  7  6  2
Thiruvananthapuram - Nagercoil *    1  0  1  2  0  5  3  4  1  4  6  4  5  3  5  3  5  4  3  7  3  3  1  3
Shoranur - Palakkad                20 15 10  5  4  7  7  7  9  8 12 10  8 11  8  7 10  5  8  6  6 10  8 13
Palakkad - Coimbatore              14 13 13  6  7  3  8  8  8  6 10 15  7 10  7  7  6  6  7  5  7  7 12 14
Shoranur - Nilambur *               0  0  0  0  2  0  1  1  1  1  1  2  0  0  1  1  1  1  1  1  1  1  1  0
Thrissur - Guruvayur *              0  1  0  1  0  1  1  1  1  1  0  1  0  1  0  0  0  0  1  0  1  1  0  2
Nagercoil - Tirunelveli             6  5  3  4  4  5  5  6  5  6  4  4  6  5  3  3  4  6  5  5  2  5  5  4
Tirunelveli - Madurai               6 14  9  7  7  4  5  9  4 10  7  9  4  4  5  7  7  6  5  7  5  4  8  7
Madurai - Dindigul                 14 14 12  8  8  6  8  8 12  4  9  8 10  9  9 10 13  8  5  6  7 12  5 11
Palakkad - Pollachi *               0  1  2  0  2  1  1  1  2  1  2  0  1  1  1  0  2  1  1  1  1  2  3  1
Pollachi - Palani *                 1  2  2  1  3  2  3  1  2  3  2  2  2  2  3  2  2  3  3  3  1  1  2  2
Palani - Dindigul *                 2  3  1  3  1  1  3  3  2  2  2  2  2  3  2  3  1  4  4  1  1  1  1  2
Pollachi - Podanur *                1  0  0  1  1  3  3  0  3  1  2  3  2  3  0  3  4  1  0  1  0  4  1  1

Trains running at once: most 179 at 17:10; by the hour 149 148 143 136 123 138 163 164 163 163 174 176 172 161 160 176 175 179 174 173 161 161 154 148
  with 10% of slack only, all: most 142; by the hour 115 113 107 95 94 93 116 133 134 133 136 127 123 120 121 136 142 141 134 124 116 112 109 110
  with 10% of slack only, without the spare ones: most 114; by the hour 87 81 78 72 73 81 103 114 114 107 106 98 96 97 99 109 114 114 112 100 90 86 86 83

Single track: the section with the most of the day taken on each stretch, trains by it, minutes taken
(running time + 3 minutes a train), share of the day, of its fullest three hours, and pairs of opposing
trains that would meet inside a section at the listed times (each needs a few minutes' shift or a wait)
  Ernakulam - Ambalappuzha         KUMM-TUVR: 75 trains, 1273 min, 88% of the day, 142% of three hours; room for 50 at 60% of the day; meets on the whole stretch 129
                                   without the spare ones: 53 trains, 64% of the day
  Thiruvananthapuram - Nagercoil   ERL-KZT: 76 trains, 1259 min, 87% of the day, 133% of three hours; room for 52 at 60% of the day; meets on the whole stretch 112
                                   without the spare ones: 66 trains, 75% of the day
  dindigul                         NBPB-NCJ: 84 trains, 754 min, 52% of the day, 78% of three hours; room for 96 at 60% of the day; meets on the whole stretch 20
                                   without the spare ones: 68 trains, 42% of the day
  guruvayur                        GUV-PNQ: 14 trains, 320 min, 22% of the day, 50% of three hours; room for 37 at 60% of the day; meets on the whole stretch 2
                                   without the spare ones: 14 trains, 22% of the day
  kottayam                         ERN-ERSD: 142 trains, 1241 min, 86% of the day, 119% of three hours; room for 98 at 60% of the day; meets on the whole stretch 29
                                   without the spare ones: 102 trains, 61% of the day
  nilambur                         AAM-SRR: 18 trains, 766 min, 53% of the day, 90% of three hours; room for 20 at 60% of the day; meets on the whole stretch 14
                                   without the spare ones: 18 trains, 53% of the day
  palakkad                         SRR-SRRA: 68 trains, 537 min, 37% of the day, 60% of three hours; room for 109 at 60% of the day; meets on the whole stretch 3
                                   without the spare ones: 56 trains, 30% of the day
  podanur                          CNV-POY: 38 trains, 879 min, 61% of the day, 118% of three hours; room for 37 at 60% of the day; meets on the whole stretch 27
                                   without the spare ones: 38 trains, 61% of the day
  pollachi                         API-ODC: 50 trains, 963 min, 66% of the day, 95% of three hours; room for 44 at 60% of the day; meets on the whole stretch 92
                                   without the spare ones: 48 trains, 64% of the day
  tiruchendur                      PCO-TEN: 22 trains, 256 min, 17% of the day, 45% of three hours; room for 74 at 60% of the day; meets on the whole stretch 3
                                   without the spare ones: 22 trains, 17% of the day
```
