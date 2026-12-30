from _painted import *


def recipe():
    return effect('Stone_Impact', 'Stone Impact', 'hit', 'earth', 0.7, [
        ground_ring('Dust ring', (226, 200, 154, 220), life=14, delay=1, thickness=.35),
        *painted_burst('T_Cloud01', 1.45, (84, 62, 42, 225), (190, 158, 114, 255), (240, 220, 180, 255), life=17),
        bits('Rocks', 'T_Rock01', 9, (196, 180, 160, 255), (150, 134, 118, 255), (.7, 1.3), .26, (18, 26), 1, gravity=.006, stretch=1.0),
        star('Contact', (255, 244, 214, 255), 1.4, life=4),
        puffs('Settling dust', (198, 172, 130, 170), 5, (.6, .9), (22, 32), 6, rise=.008, spread=.7),
    ], peak=.03, impact=.4, delivery=TARGETED, design='Painted dust billows out of the hit and stone chunks tumble away.')
