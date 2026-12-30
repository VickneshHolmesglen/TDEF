from _painted import *


def recipe():
    return effect('Scald', 'Scald', 'element', 'water', 0.9, [
        ground_ring('Heat ring', (255, 214, 170, 220), life=16, delay=1, thickness=.18),
        *painted_burst('T_Cloud01', 1.3, (120, 140, 160, 200), (226, 236, 244, 255), (255, 255, 255, 255), life=18),
        star('Contact', (255, 226, 178, 255), 1.7, life=6),
        puffs('Steam shade', (150, 170, 188, 190), 7, (.55, .85), (30, 44), 3, rise=.026, spread=.6, texture='T_Cloud01'),
        puffs('Steam', (246, 250, 255, 235), 7, (.45, .7), (30, 44), 4, rise=.028, spread=.6, texture='T_Cloud01'),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Ice flashes to steam: a warm star, then white billows climbing and tearing apart.')
