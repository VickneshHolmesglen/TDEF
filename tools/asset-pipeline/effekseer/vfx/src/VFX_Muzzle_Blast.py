from _painted import *


def recipe():
    return effect('Muzzle_Blast', 'Muzzle Blast', 'hit', 'fire', 0.45, [
        puffs('Smoke', (150, 140, 134, 220), 5, (.6, .9), (16, 24), 1, rise=.006, spread=.2, texture='T_Cloud01', velocity=[[.03, .06], [-.01, .02], 0]),
        solid('Blast rim', 'T_Cloud01', INK, 1.15, 9, 0, 20, position=[.45, 0, 0]),
        solid('Blast', 'T_Cloud01', (250, 140, 40, 255), .95, 8, 0, 20, position=[.45, 0, 0]),
        star('Flash', (255, 248, 214, 255), 1.5, life=4),
        bits('Sparks', 'T_Spark01', 5, (255, 220, 110, 255), (240, 120, 30, 255), (.8, 1.2), .12, (8, 13), 0, stretch=2.4, spawn=dict(shape='Sphere', radius=[0, .1], rotate=False), travel=dict(end=[[.8, 1.6], [-.4, .5], 0], easing='EaseOutQuartic')),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A tongue of fire and smoke driven along +X, the way the shot leaves.')
