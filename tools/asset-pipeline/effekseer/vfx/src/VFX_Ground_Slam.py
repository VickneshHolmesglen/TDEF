from _painted import *


def recipe():
    return effect('Ground_Slam', 'Ground Slam', 'hit', 'earth', 1.0, [
        solid('Cracks', 'T_Crack01', (40, 28, 22, 235), 1.9, 52, 0, 15, end=.6, rotation=[-52, 0, 15], billboard='Fixed', size_curve=[[0, .4], [8, 1], [100, 1.02]], fade_out=20),
        ground_ring('Dust wave', (232, 208, 164, 235), size=1.05, life=17, delay=1, thickness=.38),
        puffs('Rolling dust', (188, 160, 118, 225), 9, (.45, .7), (24, 36), 1, rise=.006, spread=.8, texture='T_Cloud01'),
        bits('Stones', 'T_Rock01', 12, (196, 180, 160, 255), (150, 134, 118, 255), (.6, 1.15), .22, (22, 32), 1, gravity=.007),
        star('Contact', (255, 242, 206, 255), 1.3, life=4),
    ], peak=.03, impact=.4, delivery=TARGETED, design='The ground cracks under a ring of dust while stones jump.')
