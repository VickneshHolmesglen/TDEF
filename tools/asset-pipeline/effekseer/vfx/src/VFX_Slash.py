from _painted import *


def recipe():
    return effect('Slash', 'Slash', 'hit', 'physical', 0.4, [
        solid('Blade rim', 'T_Slash02', (64, 40, 40, 235), 2.25, 12, 0, 0, billboard='Fixed', end=.95, size_curve=[[0, .55], [25, 1], [100, 1.08]]),
        solid('Blade', 'T_Slash02', (255, 240, 232, 255), 2.05, 11, 0, 0, billboard='Fixed', end=.95, size_curve=[[0, .55], [25, 1], [100, 1.08]]),
        star('Cut glint', (255, 255, 255, 255), 1.1, life=5, delay=1, angle=30),
        bits('Sparks', 'T_Spark01', 8, (255, 244, 236, 255), (220, 170, 160, 255), (.7, 1.3), .1, (10, 16), 1, stretch=2.2),
    ], peak=.03, impact=.4, delivery=TARGETED, design='One bright painted crescent cuts across, followed by thin sparks; near-white so the game can tint it.')
