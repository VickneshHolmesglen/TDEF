from _painted import *


def recipe():
    return effect('Fire_Impact', 'Fire Impact', 'element', 'fire', .7, [
        ground_ring('Heat ring', (255, 150, 50, 230), life=13, delay=1),
        puffs('Smoke', (74, 58, 54, 220), 5, (.7, 1.0), (24, 34), 7, rise=.02),
        *painted_burst('T_Cloud01', 1.55, INK, (240, 92, 24, 255), (255, 205, 70, 255), life=17),
        star('Contact', (255, 248, 215, 255), 1.9, life=5),
        bits('Embers', 'T_Shard01', 9, (255, 190, 60, 255), (215, 50, 15, 255), (.8, 1.5), .13, (16, 26), 1, stretch=1.5),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A painted fireball with a dark rim bursts, throws embers and leaves smoke.')
