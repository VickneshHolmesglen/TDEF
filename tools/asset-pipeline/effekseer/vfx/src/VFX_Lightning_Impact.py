from _painted import *


def recipe():
    return effect('Lightning_Impact', 'Lightning Impact', 'element', 'lightning', 0.45, [
        sprite('Fork', 'T_Bolt01', (255, 238, 110, 255), size=2.3, life=7, delay=0, rotation=[0, 0, 10], blend='Blend', fade_in=0, fade_out=2),
        sprite('Restrike', 'T_Bolt01', (255, 246, 170, 255), size=2.0, life=7, delay=7, rotation=[0, 0, 58], blend='Blend', fade_in=0, fade_out=4),
        star('Contact rim', (120, 84, 170, 255), 1.75, life=6, angle=15),
        star('Contact', (255, 255, 235, 255), 1.45, life=6, angle=15),
        bits('Sparks', 'T_Spark01', 10, (255, 244, 140, 255), (240, 190, 50, 255), (.8, 1.5), .13, (9, 15), 1, stretch=2.6),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Forked bolts snap outward twice around a white star, with hard sparks.')
