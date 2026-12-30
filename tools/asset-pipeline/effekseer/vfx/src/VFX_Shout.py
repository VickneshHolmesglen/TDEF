from _painted import *


def recipe():
    return effect('Shout', 'Shout', 'element', 'physical', 0.6, [
        sprite('Line rims', 'T_SpeedLines01', (62, 40, 40, 215), size=1.6, life=15, delay=0, blend='Blend', size_curve=[[0, .3], [40, .95], [100, 1.15]], fade_in=0, fade_out=7),
        sprite('Lines', 'T_SpeedLines01', (255, 255, 255, 255), size=1.5, life=14, delay=0, blend='Blend', size_curve=[[0, .3], [40, .95], [100, 1.15]], fade_in=0, fade_out=7),
        ground_ring('Wave', (255, 255, 255, 230), life=22, delay=1, thickness=.2, squash=0),
        puffs('Kicked dust', (214, 196, 170, 200), 7, (.25, .4), (20, 30), 2, rise=.004, spread=.7, texture='T_Cloud01'),
        star('Roar', (255, 255, 255, 255), .8, life=5),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Hard speed lines burst off the caster over a rolling wave; near-white so the game can tint it.')
