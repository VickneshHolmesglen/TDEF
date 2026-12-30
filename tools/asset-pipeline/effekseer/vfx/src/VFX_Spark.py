from _painted import *


def recipe():
    return effect('Spark', 'Spark', 'hit', 'physical', 0.3, [
        star('Contact rim', (60, 52, 56, 230), 1.6, life=5, angle=12),
        star('Contact', (255, 255, 255, 255), 1.3, life=5, angle=12),
        bits('Sparks', 'T_Spark01', 9, (255, 255, 255, 255), (200, 196, 204, 255), (.9, 1.6), .16, (9, 15), 0, gravity=.004, stretch=2.4),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A hard little star and flying sparks; near-white so the game can tint it.')
