from _painted import *


def recipe():
    return effect('Poison_Impact', 'Poison Impact', 'element', 'poison', 0.8, [
        ground_ring('Slick', (120, 190, 50, 210), life=20, delay=1, thickness=.5),
        *painted_burst('T_Cloud01', 1.4, (28, 52, 18, 235), (104, 176, 44, 255), (206, 240, 96, 255), life=19),
        bits('Drops', 'T_Dot01', 9, (128, 204, 52, 255), (64, 120, 28, 255), (.7, 1.3), .15, (16, 26), 1, gravity=.004, stretch=1.3),
        puffs('Bubble rims', (40, 84, 22, 255), 6, (.16, .3), (22, 34), 5, rise=.022, spread=.6, texture='T_Bubble01', cutoff=0),
        puffs('Fumes', (150, 196, 84, 170), 4, (.6, .9), (24, 34), 8, rise=.012),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A dark-rimmed toxic glob splats, throws drops and lets bubbles rise.')
