from _painted import *


def recipe():
    return effect('Blessing', 'Blessing', 'element', 'holy', 1.2, [
        ground_ring('Halo', (255, 255, 255, 230), life=26, delay=0, thickness=.16),
        solid('Glow', 'T_SoftCircle', (255, 255, 255, 190), 1.8, 44, 0, end=.2, rotation=[-52, 0, 0], billboard='Fixed', fade_out=24),
        puffs('Glints', (255, 255, 255, 255), 16, (.2, .34), (34, 54), 0, rise=.026, spread=.75, texture='T_Glint01', cutoff=0, interval=1, spin=[0, 0, 0], rotation=[0, 0, 0]),
        star('Kindle', (255, 255, 255, 255), 1.0, life=8, texture='T_Flare01'),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Light gathers on the ground and motes and stars climb; near-white so the game can tint it.')
