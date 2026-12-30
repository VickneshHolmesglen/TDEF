from _painted import *


def recipe():
    return effect('Combust', 'Combust', 'element', 'fire', 0.8, [
        ground_ring('Toxic ring', (132, 220, 62, 240), life=18, delay=1, thickness=.2),
        solid('Toxic skirt', 'T_Cloud01', (92, 168, 40, 240), 1.95, 20, 0, 60),
        *painted_burst('T_Cloud01', 1.45, INK, (244, 104, 26, 255), (255, 224, 96, 255), life=17, delay=2),
        star('Contact', (252, 255, 214, 255), 2.0, life=5),
        bits('Embers', 'T_Shard01', 10, (255, 190, 60, 255), (110, 180, 40, 255), (.8, 1.4), .11, (16, 26), 2, stretch=1.6),
        puffs('Green smoke', (96, 122, 62, 210), 5, (.6, .9), (24, 34), 9, rise=.02),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Fire ignites poison: an orange fireball inside a toxic green rim, with green smoke.')
