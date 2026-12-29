# How wide the platforms are

The game's data gives every one-faced (outer) platform 3.4 m. The 47 platform outlines that people have drawn
from satellite pictures along this route say 3.2 to 7.1 m for such platforms, most of them about 5.2 m. Islands are
right already: about 8.5 m here, 7 to 12.7 m there.

So behind an outer platform's back edge the floor runs on, .8 to 3.5 m deep, where there is room, and the fence
stands at its far side. The data keeps its 3.4 m: tracks, copings, roofs, columns, lamps, footbridges and the places
where people wait do not move. The walker may use the new floor. Off: `ON := false` in `game/platform_back.gd`
(or `TRAIN_GAME_NO_PLATFORM_BACKS=1` for a comparison); nothing else has to be changed.

How deep, every 3 m, is worked out beforehand by `tools/bake_platform_backs.gd` into `game/platform_back_table.gd`. It stops at other tracks, station buildings,
ways out, footbridges, mapped roads, houses and water, ground more than .9 m above or 2.6 m below the rails, and at
signals, boxes and boards. Masts of the overhead line may stand in the floor, as real ones do. The scenery keeps
trees and houses off it (`vegetation_clearance.gd`). The real houses of the open data count too. Everything
else beside the line keeps its place: `tools/compare_platform_backs.gd` builds every scenery tile that a strip
reaches with and without the strips, headless, and names each house, tree or garden plant that differs. Run the tool again after a change to stations, roads or masts;
`tests/test_platform_back.gd` says when it no longer fits.

On the open strip stand benches with their backs to the wall, flowerpots, a tap or two, a waiting load and, where it is
1.6 m deep and more and the line runs straight past, a tree in a round seat (`station_life_kit.gd _behind()`): 61 trees on
the whole map, mango in Kerala, neem in Tamil Nadu, crowns 5 m wide whose edge keeps 3.6 m from the track's middle. Big and
town stations have most, small ones a bench here and there, halts nothing. Which thing stands where is made up.

The back floor of every platform (cement, granite, kota) is grey, stained by water in wide patches, and in the open about
a third darker than it was; the last .7 m before the strip's wall darken to its foot (`station_surface.gdshader`).

## Where an island runs out between two tracks

An island is laid out by one width, but its two roads may close in towards the points. `station_platform_civil.gd`
`reach()` says where the floor really ends at each metre. Benches, bins, shed columns, lamp posts, the kit, waiting
and seated people and the walker's map keep to it (`tests/test_narrow_islands.gd`, every platform of the map). It is
narrowest at Vanchi Maniyachchi P3/P4: .8 m of floor.

**The shed roofs** follow the floor too (`roof_share()`): the columns stay where they are, and the half of the roof beyond
them is drawn in to the other road's coping and the usual .5 m over it. Before 29 December it kept the island's full width
and stood over the next track: 5.8 m past the coping at Madurai P7/P8, 3.0 m at Tirunelveli P4/P5, 2.9 m at Madurai P2/P3,
and by less at six more islands. Shade and shelter go by the shed's length and by who stands on the floor, as before.

## Widths you can correct

"survey": from the outline on the map. **"guess": by the size of the station only** (large 6.0, town 5.4, small 4.9,
halt 4.5 m, each up to .45 m more or less so that no two are alike). To correct one, put it into
`tools/platform_widths.json`, for a station `"KTYM": 6.5` or one platform `"KTYM/1": 6.5`, and run the tool.
"Deeper over" is how much of the platform's length has room for more floor.

<!-- list -->

| Station | Platform | Width m | From | Deeper over |
|---|---|---|---|---|
| ERS Ernakulam Junction | 1 | 6.8 | survey | 78 % |
| MAKM Mararikulam | 2 | 3.7 | survey | 0 % |
| ALLP Alappuzha | 1 | 7.2 | survey | 71 % |
| ALLP Alappuzha | 2 | 7.3 | survey | 90 % |
| AMPA Ambalappuzha | 3 | 5.6 | survey | 88 % |
| TZH Takazhi | 1 | 5.4 | survey | 70 % |
| KYJ Kayamkulam Junction | 5 | 4.3 | survey | 73 % |
| IRP Iravipuram | 1 | 4.1 | survey | 0 % |
| IRP Iravipuram | 2 | 6.4 | survey | 69 % |
| KVU Kadakavur | 1 | 6.9 | survey | 92 % |
| MQU Murukkampuzha | 1 | 5.0 | survey | 0 % |
| TVP Thiruvananthapuram Pettah | 1 | 3.6 | survey | 0 % |
| TVP Thiruvananthapuram Pettah | 2 | 3.8 | survey | 0 % |
| BRAM Balaramapuram | 1 | 7.3 | survey | 78 % |
| ERL Eraniel | 1 | 4.9 | survey | 90 % |
| ERL Eraniel | 2 | 5.5 | survey | 77 % |
| CLT Kozhikode | 4 | 5.6 | guess | 77 % |
| KUL Kallayi | 1 | 4.5 | guess | 75 % |
| KUL Kallayi | 2 | 4.5 | guess | 0 % |
| FK Feroke | 3 | 4.6 | guess | 93 % |
| FK Feroke | 4 | 4.6 | guess | 85 % |
| KN Kadalundi | 1 | 5.3 | guess | 85 % |
| KN Kadalundi | 2 | 5.3 | guess | 93 % |
| VLI Vallikunnu | 1 | 4.9 | guess | 85 % |
| VLI Vallikunnu | 2 | 4.9 | guess | 92 % |
| PGI Parappanangadi | 2 | 5.3 | guess | 93 % |
| PGI Parappanangadi | 3 | 5.3 | guess | 85 % |
| TA Tanur | 2 | 5.8 | guess | 85 % |
| TIR Tirur | 2 | 5.6 | guess | 85 % |
| TUA Tirunavaya | 1 | 5.3 | guess | 93 % |
| TUA Tirunavaya | 3 | 5.3 | guess | 84 % |
| KTU Kuttippuram | 3 | 4.6 | guess | 93 % |
| KTU Kuttippuram | 4 | 4.6 | guess | 84 % |
| PUM Pallippuram | 3 | 4.8 | guess | 93 % |
| PUM Pallippuram | 4 | 4.8 | guess | 85 % |
| PTB Pattambi | 1 | 5.2 | guess | 84 % |
| PTB Pattambi | 2 | 5.2 | guess | 93 % |
| KRKD Karakad | 3 | 5.2 | guess | 93 % |
| KRKD Karakad | 4 | 5.2 | guess | 85 % |
| SRR Shoranur Junction | 2 | 6.4 | guess | 94 % |
| SRR Shoranur Junction | 4 | 6.4 | guess | 94 % |
| SRR Shoranur Junction | 5 | 6.4 | guess | 87 % |
| SRR Shoranur Junction | 6 | 6.4 | guess | 70 % |
| SRR Shoranur Junction | 6 | 6.4 | guess | 91 % |
| VTK Vallathol Nagar | 4 | 5.0 | guess | 86 % |
| MUC Mullurkara | 1 | 4.2 | guess | 0 % |
| MUC Mullurkara | 2 | 4.2 | guess | 0 % |
| WKI Wadakkanchery | 3 | 5.2 | guess | 93 % |
| WKI Wadakkanchery | 4 | 5.2 | guess | 85 % |
| MGK Mulankunnathukavu | 1 | 5.5 | guess | 84 % |
| PNQ Punkunnam | 1 | 4.1 | guess | 0 % |
| PNQ Punkunnam | 2 | 4.1 | guess | 0 % |
| TCR Thrissur | 1 | 6.4 | guess | 78 % |
| TCR Thrissur | 4 | 6.4 | guess | 94 % |
| OLR Ollur | 3 | 5.3 | guess | 91 % |
| OLR Ollur | 4 | 5.3 | guess | 85 % |
| PUK Pudukad | 3 | 5.2 | guess | 94 % |
| PUK Pudukad | 4 | 5.2 | guess | 85 % |
| NYI Nellayi | 1 | 4.1 | guess | 0 % |
| NYI Nellayi | 2 | 4.1 | guess | 0 % |
| IJK Irinjalakuda | 1 | 4.5 | guess | 78 % |
| IJK Irinjalakuda | 3 | 4.5 | guess | 87 % |
| CKI Chalakudi | 1 | 5.8 | guess | 85 % |
| DINR Divine Nagar | 1 | 4.4 | guess | 79 % |
| DINR Divine Nagar | 2 | 4.4 | guess | 85 % |
| KRAN Koratti Angadi | 1 | 4.9 | guess | 92 % |
| KRAN Koratti Angadi | 2 | 4.9 | guess | 98 % |
| KUC Karukutty | 1 | 4.9 | guess | 85 % |
| KUC Karukutty | 2 | 4.9 | guess | 91 % |
| AFK Angamali for Kaladi | 4 | 5.2 | guess | 85 % |
| CWR Chovvara | 1 | 4.4 | guess | 76 % |
| CWR Chovvara | 2 | 4.4 | guess | 82 % |
| AWY Aluva | 1 | 5.7 | guess | 85 % |
| KLMR Kalamassery | 2 | 5.3 | guess | 93 % |
| KLMR Kalamassery | 3 | 5.3 | guess | 85 % |
| IPL Idappally | 3 | 4.6 | guess | 93 % |
| IPL Idappally | 4 | 4.6 | guess | 85 % |
| ERN Ernakulam Town | 3 | 5.0 | guess | 94 % |
| ERN Ernakulam Town | 4 | 5.0 | guess | 85 % |
| ERS Ernakulam Junction | 2 | 5.7 | guess | 93 % |
| ERS Ernakulam Junction | 4 | 5.7 | guess | 93 % |
| ERS Ernakulam Junction | 7 | 5.7 | guess | 64 % |
| TNU Tirunettur | 1 | 5.0 | guess | 86 % |
| TNU Tirunettur | 2 | 5.0 | guess | 91 % |
| KUMM Kumbalam | 3 | 4.7 | guess | 88 % |
| AROR Aroor | 1 | 4.1 | guess | 0 % |
| AROR Aroor | 2 | 4.1 | guess | 0 % |
| EZP Ezhupunna | 1 | 4.5 | guess | 59 % |
| EZP Ezhupunna | 2 | 4.5 | guess | 81 % |
| TUVR Turavur | 2 | 4.5 | guess | 72 % |
| TUVR Turavur | 3 | 4.5 | guess | 88 % |
| VAY Vayalar | 1 | 4.1 | guess | 0 % |
| VAY Vayalar | 2 | 4.1 | guess | 0 % |
| SRTL Cherthala | 1 | 5.5 | guess | 89 % |
| SRTL Cherthala | 2 | 5.5 | guess | 75 % |
| SRTL Cherthala | 3 | 5.5 | guess | 80 % |
| TRVZ Tiruvizha | 1 | 4.1 | guess | 0 % |
| TRVZ Tiruvizha | 2 | 4.1 | guess | 0 % |
| MAKM Mararikulam | 3 | 4.9 | guess | 94 % |
| KAVR Kalavur | 1 | 4.5 | guess | 23 % |
| KAVR Kalavur | 2 | 4.5 | guess | 82 % |
| TMPY Tumboli | 1 | 4.5 | guess | 56 % |
| TMPY Tumboli | 2 | 4.5 | guess | 40 % |
| ALLP Alappuzha | 3 | 6.2 | guess | 94 % |
| PUPR Punnapra | 1 | 4.3 | guess | 73 % |
| PUPR Punnapra | 2 | 4.3 | guess | 83 % |
| AMPA Ambalappuzha | 1 | 5.5 | guess | 60 % |
| AMPA Ambalappuzha | 2 | 5.5 | guess | 90 % |
| KVTA Karuvatta | 1 | 4.7 | guess | 79 % |
| KVTA Karuvatta | 2 | 4.7 | guess | 87 % |
| HAD Haripad | 3 | 4.9 | guess | 89 % |
| HAD Haripad | 4 | 4.9 | guess | 83 % |
| CHPD Cheppad | 1 | 5.6 | guess | 84 % |
| OCR Ochira | 1 | 5.1 | guess | 0 % |
| OCR Ochira | 3 | 5.1 | guess | 82 % |
| KPY Karunagapalli | 1 | 5.6 | guess | 94 % |
| KPY Karunagapalli | 3 | 5.6 | guess | 94 % |
| KPY Karunagapalli | 4 | 5.6 | guess | 80 % |
| STKT Sasthankotta | 3 | 5.3 | guess | 59 % |
| STKT Sasthankotta | 4 | 5.3 | guess | 63 % |
| MQO Munroturuttu | 1 | 4.6 | guess | 73 % |
| MQO Munroturuttu | 2 | 4.6 | guess | 80 % |
| PRND Perinad | 3 | 4.6 | guess | 93 % |
| PRND Perinad | 4 | 4.6 | guess | 83 % |
| QLN Kollam Junction | 2 | 6.4 | guess | 88 % |
| QLN Kollam Junction | 4 | 6.4 | guess | 87 % |
| QLN Kollam Junction | 5 | 6.4 | guess | 66 % |
| QLN Kollam Junction | 6 | 6.4 | guess | 80 % |
| MYY Mayyanad | 1 | 5.3 | guess | 69 % |
| MYY Mayyanad | 2 | 5.3 | guess | 82 % |
| PVU Paravur | 1 | 5.7 | guess | 90 % |
| PVU Paravur | 3 | 5.7 | guess | 28 % |
| PVU Paravur | 4 | 5.7 | guess | 63 % |
| KFI Kappil | 1 | 5.1 | guess | 87 % |
| KFI Kappil | 2 | 5.1 | guess | 74 % |
| EVA Edavai | 1 | 5.2 | guess | 85 % |
| EVA Edavai | 2 | 5.2 | guess | 59 % |
| VAK Varkala Sivagiri | 3 | 5.1 | guess | 64 % |
| VAK Varkala Sivagiri | 4 | 5.1 | guess | 21 % |
| AMY Akathumuri | 1 | 4.8 | guess | 56 % |
| AMY Akathumuri | 2 | 4.8 | guess | 76 % |
| KVU Kadakavur | 3 | 5.8 | guess | 64 % |
| KVU Kadakavur | 4 | 5.8 | guess | 52 % |
| CRY Chirayinkeezh | 1 | 4.8 | guess | 73 % |
| CRY Chirayinkeezh | 2 | 4.8 | guess | 75 % |
| PGZ Perunguzhi | 1 | 4.7 | guess | 81 % |
| PGZ Perunguzhi | 2 | 4.7 | guess | 85 % |
| KXP Kaniyapuram | 1 | 5.3 | guess | 49 % |
| KXP Kaniyapuram | 2 | 5.3 | guess | 32 % |
| KZK Kazhakuttam | 3 | 5.8 | guess | 64 % |
| VELI Veli | 1 | 4.3 | guess | 36 % |
| TVCN Thiruvananthapuram North | 5 | 6.4 | guess | 71 % |
| TVCN Thiruvananthapuram North | 6 | 6.4 | guess | 73 % |
| TVC Thiruvananthapuram Central | 1 | 5.9 | guess | 42 % |
| TVC Thiruvananthapuram Central | 4 | 5.9 | guess | 72 % |
| TVC Thiruvananthapuram Central | 5 | 5.9 | guess | 87 % |
| NEM Thiruvananthapuram South | 1 | 5.0 | guess | 90 % |
| NEM Thiruvananthapuram South | 2 | 5.0 | guess | 80 % |
| BRAM Balaramapuram | 2 | 4.6 | guess | 72 % |
| NYY Neyyattinkara | 1 | 5.1 | guess | 77 % |
| NYY Neyyattinkara | 2 | 5.1 | guess | 86 % |
| AMVA Amaravila | 1 | 4.9 | guess | 37 % |
| AMVA Amaravila | 2 | 4.9 | guess | 62 % |
| DAVM Dhanuvachapuram | 1 | 5.3 | guess | 82 % |
| PASA Parassala | 1 | 5.0 | guess | 90 % |
| PASA Parassala | 2 | 5.0 | guess | 77 % |
| KZTW Kulitturai West | 1 | 4.9 | guess | 70 % |
| KZTW Kulitturai West | 2 | 4.9 | guess | 82 % |
| KZT Kulitturai | 1 | 4.9 | guess | 92 % |
| KZT Kulitturai | 2 | 4.9 | guess | 78 % |
| PYD Palliyadi | 1 | 4.3 | guess | 71 % |
| PYD Palliyadi | 2 | 4.3 | guess | 83 % |
| VRLR Viranialur | 1 | 4.7 | guess | 44 % |
| NJT Nagercoil Town | 1 | 4.4 | guess | 76 % |
| NJT Nagercoil Town | 2 | 4.4 | guess | 91 % |
| NJT Nagercoil Town | 3 | 4.4 | guess | 80 % |
| NCJ Nagercoil Junction | 5 | 6.3 | guess | 93 % |
| NCJ Nagercoil Junction | 6 | 6.3 | guess | 90 % |
| TRTR Thrippunithura | 3 | 5.0 | guess | 93 % |
| TRTR Thrippunithura | 4 | 5.0 | guess | 85 % |
| KFE Chottanikkara Road | 1 | 4.8 | guess | 92 % |
| KFE Chottanikkara Road | 2 | 4.8 | guess | 97 % |
| MNTT Mulanturutti | 3 | 4.9 | guess | 93 % |
| MNTT Mulanturutti | 4 | 4.9 | guess | 85 % |
| KPTM Kanjiramittam | 1 | 4.9 | guess | 91 % |
| KPTM Kanjiramittam | 2 | 4.9 | guess | 93 % |
| PVRD Piravom Road | 4 | 5.4 | guess | 85 % |
| VARD Vaikom Road | 4 | 5.8 | guess | 85 % |
| KDTY Kaduturutti Halt | 1 | 4.2 | guess | 0 % |
| KDTY Kaduturutti Halt | 2 | 4.2 | guess | 0 % |
| KRPP Kuruppanthara | 3 | 5.3 | guess | 93 % |
| KRPP Kuruppanthara | 4 | 5.3 | guess | 85 % |
| ETM Ettumanur | 1 | 5.6 | guess | 93 % |
| ETM Ettumanur | 2 | 5.6 | guess | 93 % |
| ETM Ettumanur | 4 | 5.6 | guess | 86 % |
| KFQ Kumaranallur | 1 | 4.9 | guess | 88 % |
| KFQ Kumaranallur | 2 | 4.9 | guess | 92 % |
| KTYM Kottayam | 5 | 6.2 | guess | 94 % |
| KTYM Kottayam | 6 | 6.2 | guess | 78 % |
| CGV Chingavanam | 3 | 5.7 | guess | 77 % |
| CGY Changanassery | 3 | 5.3 | guess | 85 % |
| TRVL Tiruvalla | 3 | 5.2 | guess | 92 % |
| TRVL Tiruvalla | 4 | 5.2 | guess | 85 % |
| CNGR Chengannur | 1 | 5.2 | guess | 85 % |
| CYN Cheriyanad | 1 | 4.6 | guess | 80 % |
| CYN Cheriyanad | 2 | 4.6 | guess | 84 % |
| MVLK Mavelikara | 3 | 5.8 | guess | 85 % |
| MNUR Mannanur | 3 | 5.3 | guess | 94 % |
| MNUR Mannanur | 4 | 5.3 | guess | 86 % |
| OTP Ottappalam | 3 | 4.9 | guess | 94 % |
| OTP Ottappalam | 4 | 4.9 | guess | 86 % |
| LDY Lakkiti | 3 | 4.7 | guess | 94 % |
| LDY Lakkiti | 4 | 4.7 | guess | 86 % |
| MNY Mankara | 1 | 4.1 | guess | 0 % |
| MNY Mankara | 2 | 4.1 | guess | 0 % |
| PLL Parli | 3 | 4.9 | guess | 94 % |
| PLL Parli | 4 | 4.9 | guess | 86 % |
| PGT Palakkad Junction | 2 | 6.2 | guess | 94 % |
| PGT Palakkad Junction | 4 | 6.2 | guess | 93 % |
| PGT Palakkad Junction | 5 | 6.2 | guess | 77 % |
| KJKD Kanjikode | 2 | 5.3 | guess | 94 % |
| KJKD Kanjikode | 4 | 5.3 | guess | 86 % |
| WRA Walayar | 3 | 5.1 | guess | 86 % |
| WRA Walayar | 4 | 5.1 | guess | 89 % |
| ETMD Ettimadai | 1 | 4.9 | guess | 92 % |
| ETMD Ettimadai | 2 | 4.9 | guess | 95 % |
| MDKI Madukkarai | 3 | 5.3 | guess | 94 % |
| MDKI Madukkarai | 4 | 5.3 | guess | 86 % |
| PTJ Podanur Junction | 1 | 6.3 | guess | 94 % |
| PTJ Podanur Junction | 4 | 6.3 | guess | 93 % |
| PTJ Podanur Junction | 5 | 6.3 | guess | 78 % |
| CBE Coimbatore Junction | 2 | 6.3 | guess | 94 % |
| CBE Coimbatore Junction | 4 | 6.3 | guess | 94 % |
| CBE Coimbatore Junction | 4 | 6.3 | guess | 94 % |
| CBE Coimbatore Junction | 6 | 6.3 | guess | 79 % |
| VDKS Vadanamkurissi | 1 | 4.6 | guess | 93 % |
| VPZ Vallapuzha | 1 | 4.9 | guess | 92 % |
| KZC Kulukkallur | 1 | 4.8 | guess | 84 % |
| CQA Cherukara | 1 | 4.7 | guess | 93 % |
| AAM Angadippuram | 1 | 4.9 | guess | 86 % |
| AAM Angadippuram | 2 | 4.9 | guess | 94 % |
| PKQ Pattikkad | 1 | 4.2 | guess | 93 % |
| MLTR Melattur | 1 | 5.1 | guess | 87 % |
| MLTR Melattur | 2 | 5.1 | guess | 94 % |
| TUV Tuvvur | 1 | 4.2 | guess | 0 % |
| TDPM Thodiyapulam | 1 | 4.2 | guess | 0 % |
| VNB Vaniyambalam | 1 | 4.9 | guess | 83 % |
| VNB Vaniyambalam | 2 | 4.9 | guess | 90 % |
| NIL Nilambur Road | 1 | 4.9 | guess | 87 % |
| NIL Nilambur Road | 4 | 4.9 | guess | 80 % |
| AMLR Amala Nagar | 1 | 4.2 | guess | 93 % |
| GUV Guruvayur | 3 | 5.5 | guess | 86 % |
| THX Tovalai | 1 | 4.7 | guess | 85 % |
| THX Tovalai | 2 | 4.7 | guess | 90 % |
| AAY Aralvaymozhi | 3 | 5.8 | guess | 86 % |
| NPK N. Panakudi | 1 | 5.3 | guess | 86 % |
| NPK N. Panakudi | 3 | 5.3 | guess | 92 % |
| VLY Valliyur | 1 | 4.9 | guess | 88 % |
| VLY Valliyur | 2 | 4.9 | guess | 93 % |
| DYS Dalapatisamudram | 1 | 4.4 | guess | 83 % |
| DYS Dalapatisamudram | 2 | 4.4 | guess | 90 % |
| NNN Nanguneri | 1 | 4.7 | guess | 76 % |
| NNN Nanguneri | 2 | 4.7 | guess | 81 % |
| SGLM Sengulam | 1 | 4.9 | guess | 88 % |
| SGLM Sengulam | 2 | 4.9 | guess | 92 % |
| MP Melappalaiyam | 1 | 4.1 | guess | 0 % |
| MP Melappalaiyam | 2 | 4.1 | guess | 0 % |
| TEN Tirunelveli Junction | 2 | 6.4 | guess | 81 % |
| TAY Talaiyuthu | 1 | 4.8 | guess | 77 % |
| TAY Talaiyuthu | 2 | 4.8 | guess | 85 % |
| GDN Gangaikondan | 1 | 5.4 | guess | 86 % |
| GDN Gangaikondan | 6 | 5.4 | guess | 94 % |
| NRK Naraikkinar | 1 | 5.8 | guess | 89 % |
| NRK Naraikkinar | 2 | 5.8 | guess | 88 % |
| NRK Naraikkinar | 3 | 5.8 | guess | 80 % |
| MEJ Vanchi Maniyachchi Junction | 1 | 6.4 | guess | 77 % |
| IVL Illavalengal | 1 | 4.9 | guess | 88 % |
| IVL Illavalengal | 2 | 4.9 | guess | 91 % |
| KDU Kadambur | 1 | 5.8 | guess | 86 % |
| KDU Kadambur | 2 | 5.8 | guess | 94 % |
| KPM Kumarapuram | 1 | 4.5 | guess | 79 % |
| CVP Kovilpatti | 1 | 4.7 | guess | 79 % |
| CVP Kovilpatti | 2 | 4.7 | guess | 86 % |
| NLL Nalli | 1 | 4.7 | guess | 84 % |
| NLL Nalli | 2 | 4.7 | guess | 88 % |
| SRT Sattur | 2 | 5.3 | guess | 94 % |
| SRT Sattur | 3 | 5.3 | guess | 86 % |
| TY Tulukapati | 3 | 5.3 | guess | 94 % |
| TY Tulukapati | 4 | 5.3 | guess | 86 % |
| KGD Kalligudi | 1 | 4.4 | guess | 80 % |
| KGD Kalligudi | 2 | 4.4 | guess | 83 % |
| SVK Sivarakottai | 1 | 4.9 | guess | 75 % |
| SVK Sivarakottai | 2 | 4.9 | guess | 79 % |
| TMQ Tirumangalam | 1 | 5.3 | guess | 86 % |
| TMQ Tirumangalam | 3 | 5.3 | guess | 92 % |
| TDN Tiruparankundram | 3 | 5.0 | guess | 82 % |
| MDU Madurai Junction | 4 | 6.2 | guess | 85 % |
| MDU Madurai Junction | 5 | 6.2 | guess | 84 % |
| KON Kudalnagar | 3 | 5.1 | guess | 94 % |
| KON Kudalnagar | 5 | 5.1 | guess | 86 % |
| SER Samayanallur | 1 | 5.3 | guess | 86 % |
| SER Samayanallur | 4 | 5.3 | guess | 94 % |
| SDN Sholavandan | 3 | 5.3 | guess | 90 % |
| KYR Karupatti | 1 | 4.9 | guess | 93 % |
| KYR Karupatti | 2 | 4.9 | guess | 97 % |
| VDP Vadippatti | 1 | 5.8 | guess | 94 % |
| VDP Vadippatti | 2 | 5.8 | guess | 94 % |
| VDP Vadippatti | 3 | 5.8 | guess | 86 % |
| KQN Kodaikkanal Road | 2 | 5.8 | guess | 94 % |
| KQN Kodaikkanal Road | 4 | 5.8 | guess | 94 % |
| KQN Kodaikkanal Road | 5 | 5.8 | guess | 85 % |
| ABI Ambaturai | 2 | 5.1 | guess | 94 % |
| ABI Ambaturai | 4 | 5.1 | guess | 86 % |
| VO Vellodu | 1 | 4.5 | guess | 81 % |
| VO Vellodu | 2 | 4.5 | guess | 85 % |
| DG Dindigul Junction | 1 | 6.2 | guess | 79 % |
| DG Dindigul Junction | 2 | 6.2 | guess | 94 % |
| DG Dindigul Junction | 4 | 6.2 | guess | 93 % |
| DG Dindigul Junction | 7 | 6.2 | guess | 95 % |
| TMP Tamaraipadi | 4 | 5.0 | guess | 86 % |
| TMP Tamaraipadi | 5 | 5.0 | guess | 94 % |
| KUTR Kulathur | 1 | 5.3 | guess | 87 % |
| KUTR Kulathur | 2 | 5.3 | guess | 94 % |
| MES Madurai East | 1 | 5.2 | guess | 87 % |
| MES Madurai East | 2 | 5.2 | guess | 94 % |
| PYM Pandiyapuram | 1 | 4.7 | guess | 80 % |
| PYM Pandiyapuram | 2 | 4.7 | guess | 86 % |
| PCO Palayankottai | 1 | 5.0 | guess | 87 % |
| PCO Palayankottai | 2 | 5.0 | guess | 94 % |
| TYT Tirunelveli Town | 1 | 5.3 | guess | 86 % |
| TYT Tirunelveli Town | 2 | 5.3 | guess | 93 % |
| PGTN Palakkad Town | 1 | 5.3 | guess | 94 % |
| PGTN Palakkad Town | 2 | 5.3 | guess | 87 % |
| PDGM Pudunagaram | 2 | 4.9 | guess | 86 % |
| PDGM Pudunagaram | 3 | 4.9 | guess | 94 % |
| VDK Vadakannikapuram | 1 | 4.1 | guess | 0 % |
| VDK Vadakannikapuram | 2 | 4.1 | guess | 0 % |
| KLGD Kollengode | 2 | 5.3 | guess | 94 % |
| KLGD Kollengode | 3 | 5.3 | guess | 86 % |
| MMDA Muthalamada | 1 | 4.8 | guess | 94 % |
| MMDA Muthalamada | 2 | 4.8 | guess | 76 % |
| MXM Minatchipuram | 2 | 4.8 | guess | 94 % |
| MXM Minatchipuram | 3 | 4.8 | guess | 86 % |
| ANM Anamalai Road | 1 | 4.7 | guess | 86 % |
| ANM Anamalai Road | 2 | 4.7 | guess | 81 % |
| POY Pollachi Junction | 1 | 5.6 | guess | 76 % |
| POY Pollachi Junction | 2 | 5.6 | guess | 93 % |
| POY Pollachi Junction | 3 | 5.6 | guess | 93 % |
| GMGM Gomangalam | 1 | 5.3 | guess | 94 % |
| GMGM Gomangalam | 2 | 5.3 | guess | 86 % |
| UDT Udumalaippettai | 2 | 5.5 | guess | 86 % |
| MVRD Maivadi Road | 2 | 5.6 | guess | 86 % |
| MDKM Madathukulam | 1 | 4.4 | guess | 80 % |
| MDKM Madathukulam | 2 | 4.4 | guess | 86 % |
| PPTR Pushpattur | 1 | 5.3 | guess | 94 % |
| PPTR Pushpattur | 2 | 5.3 | guess | 86 % |
| PLNI Palani | 1 | 6.1 | guess | 94 % |
| PLNI Palani | 2 | 6.1 | guess | 77 % |
| PLNI Palani | 4 | 6.1 | guess | 94 % |
| CHPT Chatrappatti | 1 | 5.3 | guess | 94 % |
| CHPT Chatrappatti | 2 | 5.3 | guess | 85 % |
| ODC Oddanchatram | 1 | 4.8 | guess | 94 % |
| ODC Oddanchatram | 2 | 4.8 | guess | 79 % |
| API Akkaraipatti | 1 | 5.1 | guess | 94 % |
| API Akkaraipatti | 2 | 5.1 | guess | 86 % |
| CVM Kovilpalaiyam | 1 | 4.4 | guess | 86 % |
| CVM Kovilpalaiyam | 2 | 4.4 | guess | 81 % |
| NLPM Nallattipalaiyam | 1 | 4.5 | guess | 84 % |
| NLPM Nallattipalaiyam | 2 | 4.5 | guess | 75 % |
| CNV Kinathukadavu | 2 | 5.3 | guess | 90 % |
| CNV Kinathukadavu | 3 | 5.3 | guess | 94 % |
| CIM Chettipalaiyam | 1 | 4.2 | guess | 0 % |
| CIM Chettipalaiyam | 2 | 4.2 | guess | 0 % |
