from _painted import *


def recipe():
    return effect('Magic_Impact', 'Magic Impact', 'element', 'arcane', 0.6, [
        sprite('Swirl rim', 'T_Vortex01', (70, 62, 84, 235), size=2.05, life=18, delay=0, spin=[0, 0, 9], blend='Blend', size_curve=[[0, .3], [30, .9], [100, 1.1]], alpha_texture='T_NoiseTile01', cutoff=dict(start=0, end=.9, easing='EaseInCubic'), fade_in=0, fade_out=5),
        sprite('Swirl', 'T_Vortex01', (238, 232, 248, 255), size=1.85, life=17, delay=0, spin=[0, 0, 9], blend='Blend', size_curve=[[0, .3], [30, .9], [100, 1.1]], alpha_texture='T_NoiseTile01', cutoff=dict(start=0, end=.9, easing='EaseInCubic'), fade_in=0, fade_out=5),
        ground_ring('Ring', (240, 236, 250, 230), life=15, delay=2, thickness=.14),
        star('Contact', (255, 255, 255, 255), 1.6, life=6, angle=45),
        bits('Glints', 'T_Glint01', 9, (255, 255, 255, 255), (190, 182, 208, 255), (.7, 1.3), .2, (16, 26), 1, gravity=-.0008, stretch=1.2),
    ], peak=.03, impact=.4, delivery=TARGETED, design='A turning swirl opens behind a diamond star and scatters glints; near-white so the game can tint it.')
