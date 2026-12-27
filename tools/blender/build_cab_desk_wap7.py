"""The WAP7's working desk: assets/models/cabs/wap7_desk.glb, its one drawn sheet inside.

    blender --background --factory-startup --python tools/blender/build_cab_desk_wap7.py [-- --fast --keep-sheet --save]

The desk is in cab_desk_clw.py, shared with the WAP5; the parts it is made of in cab_kit.py.
Here it stands on the desk of the present cab (wap7_photoreal_v02).
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cab_kit as K, cab_desk_clw as Desk

K.begin('wap7')
Desk.draw()
Desk.materials(K.sheet_image())
Desk.desk_parts()
K.finish([((-1.46, 8.415, 2.4228), (1.46, 8.415, 2.4228), (1.46, 9.16, 2.4228), (-1.46, 9.16, 2.4228))])      # the desk top is the vehicle's own
