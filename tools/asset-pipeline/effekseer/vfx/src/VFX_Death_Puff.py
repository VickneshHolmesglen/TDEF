from _painted import *


def recipe():
    return effect('Death_Puff', 'Death Puff', 'hit', 'physical', 0.6, [
        *painted_burst('T_Cloud01', 1.5, (76, 66, 70, 215), (214, 204, 200, 250), (255, 252, 244, 255), life=16, delay=0),
        puffs('Wisps', (206, 198, 198, 200), 4, (.45, .7), (20, 30), 5, rise=.02, spread=.5),
        bits('Flecks', 'T_Shard01', 8, (250, 244, 236, 255), (160, 150, 150, 255), (.7, 1.3), .12, (14, 24), 0, gravity=.003, stretch=1.3),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A monster goes up in a painted puff with a few flecks; near-white so the game can tint it.')
