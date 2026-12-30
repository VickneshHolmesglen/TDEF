from _painted import *


def recipe():
    return effect('Ultimate', 'Ultimate', 'element', 'holy', 1.4, [
        solid('Ground light', 'T_SoftCircle', (255, 255, 255, 150), 1.9, 60, 0, end=.2, rotation=[-52, 0, 0], billboard='Fixed', fade_out=36),
        ground_ring('Wave one', (255, 255, 255, 245), size=1.0, life=26, delay=1, thickness=.2),
        ground_ring('Wave two', (236, 228, 240, 230), size=.85, life=30, delay=9, thickness=.14),
        puffs('Cloud crown', (186, 176, 190, 225), 12, (.28, .42), (34, 50), 3, rise=.007, spread=.62, texture='T_Cloud01'),
        *painted_burst('T_Cloud01', .75, (140, 122, 144, 235), (246, 240, 248, 255), (255, 255, 255, 255), life=20),
        sprite('Rays', 'T_SpeedLines01', (255, 255, 255, 255), size=1.7, life=18, delay=0, blend='Blend', size_curve=[[0, .25], [40, .95], [100, 1.15]], fade_in=0, fade_out=9),
        star('Release', (255, 255, 255, 255), 1.5, life=8),
        bits('Shards', 'T_Glint01', 12, (255, 255, 255, 255), (226, 216, 234, 255), (.6, 1.1), .24, (28, 46), 1, gravity=-.0006, stretch=1.3),
    ], peak=.03, impact=.4, delivery=TARGETED, design='The biggest beat in the game: a huge star, two waves, a crown of painted cloud and rising glints; near-white so the game can tint it.')
