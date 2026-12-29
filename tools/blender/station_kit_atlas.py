"""The shared picture of the platform kit, as a list of cells (tools/station_kit_atlas.json): the models read where each
piece lies, tools/make_station_kit_atlas.gd draws them. 2048 x 4096. Words stand twice, in Malayalam (y 1024 to 1536 and
3072 to 3584) and in Tamil 512 lower, so a station changes its language by a shift of an eighth of the picture.
  py tools/blender/station_kit_atlas.py
Generic words only: no company's name, mark or picture."""
import json, random
from pathlib import Path
S = 2048; H = 4096
cells = {}

def cell(name, x, y, w, h, **k):
    assert x + w <= S and y + h <= H, name
    for n, c in cells.items():
        a, b, cw, ch = c['r']
        assert x >= a + cw or a >= x + w or y >= b + ch or b >= y + h, (name, n)
    cells[name] = dict(r=[x, y, w, h], **k)

R = random.Random(5)
cell('white', 0, 0, 16, 16, bg='#ffffff')
cell('perf', 16, 0, 112, 112, proc='perf')            # perforated steel sheet
cell('weave', 128, 0, 128, 128, proc='weave')         # woven plastic sack
cell('jute', 256, 0, 128, 128, proc='jute')
cell('plank', 384, 0, 128, 128, proc='plank')
cell('terrazzo', 512, 0, 128, 128, proc='terrazzo')
cell('tiles', 640, 0, 128, 128, proc='tiles')
cell('brick', 768, 0, 256, 128, proc='brick')
cell('soil', 1024, 0, 128, 128, proc='soil')
cell('rust', 1152, 0, 128, 128, proc='rust')
cell('mesh', 1280, 0, 128, 128, proc='mesh')
cell('dial', 1408, 0, 128, 128, proc='dial')          # a weighing machine's dial
cell('cooler', 1536, 0, 128, 128, proc='louvre')
cell('news0', 1664, 0, 96, 128, proc='news'); cell('news1', 1760, 0, 96, 128, proc='news'); cell('news2', 1856, 0, 96, 128, proc='news')
cell('newsstack', 1952, 0, 96, 64, proc='stack'); cell('bookedge', 1952, 64, 96, 64, proc='stack')
hues = ['#c8201c', '#e8a010', '#1c58b0', '#208a3c', '#d85a18', '#7a2a8c', '#0c8c98', '#c02868', '#e8c81c', '#5c3418']
for i in range(16):                                     # packets of chips and mixture
    cell('chips%d' % i, i * 80, 128, 80, 112, proc='chips', a=hues[i % 10], b=hues[(i * 3 + 4) % 10], n=i)
for i in range(10):                                     # biscuit packets and sweets
    cell('biscuit%d' % i, 1280 + (i % 5) * 112, 128 + (i // 5) * 56, 112, 56, proc='biscuit', a=hues[(i * 3 + 1) % 10], b=hues[(i + 5) % 10], n=i)
for i in range(6):
    cell('label%d' % i, 1840 + (i % 3) * 64, 128 + (i // 3) * 56, 64, 56, proc='label', a=['#1c6cc0', '#c01818', '#e07010', '#188038', '#283088', '#d0b010'][i], n=i)
for i in range(24):                                     # book and magazine covers
    cell('cover%d' % i, i * 80, 240, 80, 112, proc='cover', a=hues[(i * 7) % 10], b=hues[(i * 3 + 2) % 10], n=i)
cell('carton', 1920, 240, 128, 112, proc='carton')
for i in range(6):                                      # hoardings, words few and general
    cell('flex%d' % i, (i % 4) * 512, 352 + (i // 4) * 256, 512, 256, proc='flex', n=i,
         a=['#1b3f8f', '#b01e2e', '#0f7a4a', '#e0a51a', '#6a1f7a', '#0e6f94'][i], b=['#f4c51c', '#f8e6c0', '#ffffff', '#8c1414', '#f6d6e6', '#ffe14a'][i],
         words=[['BRIDAL SILKS', 'WEDDING CENTRE'], ['GOLD', '916 HALLMARK JEWELLERY'], ['AYURVEDA', 'HOSPITAL & RESEARCH CENTRE'], ['SUMMER SALE', 'FURNITURE · HOME'], ['COLLEGE OF ENGINEERING', 'ADMISSIONS OPEN'], ['CEMENT', 'BUILDS YOUR HOME STRONG']][i])
for i in range(8):                                      # papers and posters on walls
    cell('poster%d' % i, 1024 + (i % 8) * 128, 608, 128, 176, proc='poster', n=i, a=hues[(i * 3) % 10], b=hues[(i * 7 + 1) % 10])
cell('table', 1024, 784, 256, 240, proc='table', a='#101418')                       # the station's working table, chalk on black
cell('timetable', 1280, 784, 192, 240, proc='timetable')
cell('fares', 1472, 784, 192, 240, proc='timetable')
cell('safety', 1664, 784, 192, 240, proc='safety')
cell('led', 1856, 784, 192, 60, proc='led', words=['12:46  PF 1'])
cell('tv', 1856, 844, 192, 110, proc='tv')
cell('plate', 1856, 954, 70, 70, proc='plate')                                      # the diamond name plate (its own picture, no name)
cell('cross', 1926, 954, 60, 60, proc='cross')
cell('mural0', 0, 864, 512, 160, proc='mural', n=0); cell('mural1', 512, 864, 512, 160, proc='mural', n=1)
W = {   # name: (x, y, w, h, bg, fg, malayalam, tamil, second line, border)
 'refresh': (0, 0, 768, 88, '#a81c18', '#ffe9a8', 'ലഘുഭക്ഷണശാല', 'சிற்றுண்டி நிலையம்', 'REFRESHMENT STALL', '#f0c020'),
 'book': (768, 0, 640, 88, '#143c78', '#ffffff', 'പുസ്തകശാല', 'புத்தக நிலையம்', 'BOOK STALL', '#e8c040'),
 'fruit': (1408, 0, 512, 88, '#1c6c30', '#fff2b0', 'പഴങ്ങൾ', 'பழங்கள்', 'FRUIT STALL', '#f0d040'),
 'tea': (0, 88, 512, 88, '#f0c81c', '#a01410', 'ചായ · കാപ്പി', 'டீ · காபி', 'TEA · COFFEE', '#a01410'),
 'water': (1024, 88, 384, 88, '#12448c', '#ffffff', 'കുടിവെള്ളം', 'குடிநீர்', 'DRINKING WATER', '#ffffff'),
 'useme': (1792, 88, 128, 88, '#106a30', '#ffffff', 'ഉപയോഗിക്കുക', 'பயன்படுத்தவும்', 'USE ME', '#ffffff'),
 'weigh': (384, 176, 384, 80, '#b41c1c', '#ffffff', 'നിങ്ങളുടെ തൂക്കം', 'உங்கள் எடை', 'YOUR WEIGHT', '#ffe040'),
 'clean': (768, 176, 640, 80, '#f4f0e0', '#0c5a28', 'സ്റ്റേഷൻ ശുചിയായി സൂക്ഷിക്കുക', 'நிலையத்தைத் தூய்மையாக வைத்திருங்கள்', 'KEEP THE STATION CLEAN', '#0c5a28'),
 'ticket': (1408, 176, 640, 80, '#f4f0e0', '#9c1410', 'ടിക്കറ്റില്ലാതെ യാത്ര ചെയ്യരുത്', 'பயணச்சீட்டு இன்றிப் பயணம் செய்யாதீர்கள்', 'DO NOT TRAVEL WITHOUT A TICKET', '#9c1410'),
 'line': (0, 256, 640, 80, '#f0c81c', '#101010', 'പാളം മുറിച്ചു കടക്കരുത്', 'தண்டவாளத்தைக் கடக்காதீர்கள்', 'DO NOT CROSS THE LINE', '#101010'),
 'save': (640, 256, 640, 80, '#dcecf4', '#12448c', 'ജലം പാഴാക്കരുത്', 'தண்ணீரை வீணாக்காதீர்கள்', 'SAVE WATER', '#12448c'),
 'smoke': (1280, 256, 512, 80, '#ffffff', '#b01410', 'പുകവലി പാടില്ല', 'புகை பிடிக்காதீர்கள்', 'NO SMOKING', '#b01410'),
 'fire': (1792, 256, 192, 80, '#b41410', '#ffffff', 'തീ', 'தீ', 'FIRE', '#ffffff'),
 'green': (896, 336, 640, 80, '#e6f0d8', '#1c5a1c', 'മരം ഒരു വരം', 'மரம் வளர்ப்போம்', 'PLANT TREES', '#1c5a1c'),
}
for n, (x, y, w, h, bg, fg, ml, ta, en, bd) in W.items():
    cell(n, x, 1024 + y, w, h, bg=bg, fg=fg, top=ml, low=en, border=bd, words=True)
    cell(n + '_ta', x, 1536 + y, w, h, bg=bg, fg=fg, top=ta, low=en, border=bd)
# --- on the walls of the building (game/station_walls.gd): pictures without a language
cell('chart0', 0, 2048, 320, 384, proc='chart', n=0); cell('chart1', 320, 2048, 320, 384, proc='chart', n=1)      # sheets off the line printer
cell('timings', 640, 2048, 512, 512, proc='timings'); cell('farelist', 1152, 2048, 384, 384, proc='farelist')
cell('map', 1536, 2048, 512, 384, proc='linemap')
for i in range(6): cell('warn%d' % i, i * 224, 2560, 224, 320, proc='warn', n=i)
for i in range(4): cell('bill%d' % i, 1344 + i * 160, 2560, 160, 224, proc='bill', n=i, a=hues[(i * 3 + 2) % 10], b=hues[(i * 7 + 3) % 10])
cell('switch', 1152, 2432, 128, 128, proc='switch'); cell('grille', 1280, 2432, 128, 128, proc='grille'); cell('counter', 1408, 2432, 128, 128, proc='counter')
cell('help139', 1536, 2432, 256, 128, proc='help'); cell('ext', 1792, 2432, 96, 128, proc='ext'); cell('horn', 1888, 2432, 96, 96, proc='horn')
cell('papers', 1344, 2784, 640, 96, proc='papers')
BLUE, CREAM_, MAR = '#12357c', '#f4efdc', '#7a1712'
W2 = {
 'p_sm': (0, 0, 448, 128, BLUE, '#ffffff', 'സ്റ്റേഷൻ മാസ്റ്റർ', 'நிலைய அதிகாரி', 'STATION MASTER', '#ffffff'),
 'p_wait': (448, 0, 448, 128, BLUE, '#ffffff', 'വിശ്രമമുറി', 'காத்திருப்பு அறை', 'WAITING ROOM', '#ffffff'),
 'p_ladies': (896, 0, 448, 128, BLUE, '#ffffff', 'വിശ്രമമുറി (സ്ത്രീകൾ)', 'பெண்கள் காத்திருப்பு அறை', 'LADIES WAITING ROOM', '#ffffff'),
 'p_booking': (1344, 0, 448, 128, BLUE, '#ffffff', 'ബുക്കിംഗ് ഓഫീസ്', 'பயணச்சீட்டு அலுவலகம்', 'BOOKING OFFICE', '#ffffff'),
 'p_parcel': (0, 128, 448, 128, BLUE, '#ffffff', 'പാർസൽ ഓഫീസ്', 'பார்சல் அலுவலகம்', 'PARCEL OFFICE', '#ffffff'),
 'p_cloak': (448, 128, 448, 128, BLUE, '#ffffff', 'ക്ലോക്ക് റൂം', 'பொருட்கள் பாதுகாப்பு அறை', 'CLOAK ROOM', '#ffffff'),
 'p_enquiry': (896, 128, 448, 128, '#f0c81c', '#101010', 'അന്വേഷണം', 'விசாரணை', 'ENQUIRY', '#101010'),
 'p_toilet': (1344, 128, 448, 128, BLUE, '#ffffff', 'ശൗചാലയം', 'கழிப்பறை', 'TOILETS', '#ffffff'),
 'p_rpf': (0, 256, 576, 128, CREAM_, '#8c1414', 'റെയിൽവേ സംരക്ഷണ സേന', 'ரயில்வே பாதுகாப்பு படை', 'RAILWAY PROTECTION FORCE', '#8c1414'),
 'h_chart': (576, 256, 512, 80, MAR, '#fff4d8', 'റിസർവേഷൻ ചാർട്ട്', 'முன்பதிவு பட்டியல்', 'RESERVATION CHART', '#fff4d8'),
 'h_time': (1088, 256, 512, 80, BLUE, '#ffe45c', 'തീവണ്ടി സമയവിവരം', 'ரயில் நேர அட்டவணை', 'TRAIN TIMINGS', '#ffe45c'),
 'h_fare': (1600, 256, 448, 80, BLUE, '#ffffff', 'യാത്രാനിരക്ക്', 'கட்டண விவரம்', 'FARE LIST', '#ffffff'),
 'h_notice': (576, 336, 384, 80, '#0f5a36', '#ffffff', 'അറിയിപ്പ്', 'அறிவிப்பு', 'NOTICE BOARD', '#ffffff'),
 'h_complain': (960, 336, 384, 80, '#b01410', '#ffffff', 'പരാതിപ്പെട്ടി', 'புகார் பெட்டி', 'COMPLAINT BOX', '#ffffff'),
 'h_aid': (1344, 336, 384, 80, '#f4f4f0', '#b01410', 'പ്രഥമശുശ്രൂഷ', 'முதலுதவி', 'FIRST AID', '#b01410'),
 'w_spit': (0, 416, 640, 88, '#f4f0e0', '#9c1410', 'ഇവിടെ തുപ്പരുത്', 'இங்கே எச்சில் துப்பாதீர்கள்', 'DO NOT SPIT HERE', '#9c1410'),
 'w_foot': (640, 416, 704, 88, '#f4f0e0', '#12357c', 'ഫുട്ബോർഡിൽ യാത്ര ചെയ്യരുത്', 'படிக்கட்டில் பயணம் செய்யாதீர்கள்', 'DO NOT TRAVEL ON THE FOOTBOARD', '#12357c'),
 'w_bridge': (1344, 416, 704, 88, '#f0c81c', '#101010', 'മേൽപ്പാലം ഉപയോഗിക്കുക', 'நடைமேம்பாலத்தைப் பயன்படுத்தவும்', 'USE THE FOOT OVER BRIDGE', '#101010'),
}
for n, (x, y, w, h, bg, fg, ml, ta, en, bd) in W2.items():
    cell(n, x, 3072 + y, w, h, bg=bg, fg=fg, top=ml, low=en, border=bd, words=True)
    cell(n + '_ta', x, 3584 + y, w, h, bg=bg, fg=fg, top=ta, low=en, border=bd)
out = Path(__file__).resolve().parents[1] / 'station_kit_atlas.json'
out.write_text(json.dumps(cells, ensure_ascii=False, indent=0), encoding='utf-8')
print(len(cells), 'cells')
