from _painted import *


def recipe():
    return effect('Frost_Impact', 'Frost Impact', 'element', 'ice', 0.7, [
        ground_ring('Frost ring', (190, 232, 255, 240), life=16, delay=1),
        *painted_burst('T_Cloud01', 1.25, (38, 74, 122, 225), (128, 196, 240, 255), (232, 248, 255, 255), life=13),
        bits('Shards', 'T_IceInk01', 8, (214, 242, 255, 255), (130, 195, 240, 255), (.7, 1.2), .34, (18, 26), 1, stretch=1.2),
        star('Contact', (246, 253, 255, 255), 1.7, life=5, angle=20),
        puffs('Cold mist', (214, 236, 250, 170), 4, (.6, .9), (20, 30), 6, rise=.004),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Painted ice shards burst out of a pale star over a frost ring; snow settles.')
