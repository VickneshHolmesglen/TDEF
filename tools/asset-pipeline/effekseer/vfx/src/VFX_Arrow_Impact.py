from _painted import *


def recipe():
    return effect('Arrow_Impact', 'Arrow Impact', 'hit', 'physical', 0.35, [
        puffs('Dust', (176, 150, 112, 200), 3, (.6, .9), (12, 18), 1, rise=.01, spread=.25),
        star('Contact rim', (96, 66, 38, 230), 1.7, life=5),
        star('Contact', (255, 246, 218, 255), 1.4, life=5),
        bits('Splinters', 'T_Shard01', 6, (168, 118, 68, 255), (110, 74, 42, 255), (.7, 1.3), .13, (12, 18), 0, gravity=.005, stretch=1.9),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A quick pale star, a puff of dust and wooden splinters.')
