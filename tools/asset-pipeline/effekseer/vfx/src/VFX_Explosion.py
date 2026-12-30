from _painted import *


def recipe():
    return effect('Explosion', 'Explosion', 'element', 'fire', 1.1, [
        solid('Scorch', 'T_SoftCircle', (40, 26, 20, 170), 1.7, 52, 3, end=.4, rotation=[-52, 0, 0], billboard='Fixed', fade_out=22),
        ground_ring('Shock', (255, 226, 160, 240), size=1.05, life=15, delay=1, thickness=.2),
        puffs('Smoke column', (66, 56, 54, 235), 7, (.7, 1.05), (36, 52), 9, rise=.022, spread=.5, texture='T_Cloud01'),
        *painted_burst('T_Cloud01', 1.75, INK, (236, 88, 22, 255), (255, 210, 84, 255), life=21),
        *painted_burst('T_Cloud01', 1.0, INK, (250, 128, 36, 255), (255, 236, 150, 255), life=16, delay=5, angle=140),
        star('Contact', (255, 250, 226, 255), 2.4, life=6),
        bits('Rocks', 'T_Rock01', 10, (140, 116, 100, 255), (92, 76, 68, 255), (.8, 1.35), .24, (24, 34), 1, gravity=.005),
        bits('Embers', 'T_Shard01', 10, (255, 200, 70, 255), (220, 60, 16, 255), (.9, 1.6), .11, (18, 32), 1, stretch=1.7),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A heavy painted blast: white star, rolling fireball, thrown rock, then a column of dark smoke over a scorch.')
