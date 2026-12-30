"""Shared painted-style layers for the game's 2D effects.

The battlefield is bright sand and grass drawn without HDR, so additive light washes out to pale yellow. Every body
here is alpha-blended: a dark rim, a saturated body and a small hot core cut from the same painted shape.
Recipe size: 1 unit = the effect's radius; the game scales the emitter to the radius in world px.
"""
from vfxkit.primitives import *

INK = (62, 26, 16, 235)


def solid(name, texture, color, size, life, delay=0, angle=0, end=.85, **kw):
    """One alpha-blended painted shape that pops open, holds, then erodes from its thin parts."""
    return sprite(name, texture, color, size=size, life=life, delay=delay, rotation=[0, 0, angle], blend='Blend',
        size_curve=[[0, .35], [22, .92], [100, 1.12]], alpha_texture='T_NoiseTile01',
        cutoff=dict(start=0, end=end, easing='EaseInCubic'), fade_in=0, fade_out=max(2, life // 5)) | kw


def painted_burst(texture, size, ink, body, core, life=16, delay=1, angle=0, core_life=.6):
    """Rim, body and core of one shape: same angle and clock, so they read as a single painted blob."""
    return [
        solid('Rim', texture, ink, size * 1.13, life + 3, delay, angle),
        solid('Body', texture, body, size, life, delay, angle),
        solid('Core', texture, core, size * .62, round(life * core_life), delay, angle + 25),
    ]


def star(name, color, size, life=4, delay=0, angle=0, texture='T_Impact01'):
    """The contact frame: a spiky painted star, gone in a few frames."""
    return sprite(name, texture, color, size=size, life=life, delay=delay, rotation=[0, 0, angle], blend='Blend',
        size_curve=[[0, .5], [30, 1], [100, .7]], fade_in=0, fade_out=2)


def bits(name, texture, count, color, color_end, reach, size, life, delay=0, gravity=.002, stretch=1.0, **kw):
    """Chunks, shards or sparks thrown outward along their own motion, then falling."""
    return sprite(name, texture, color, color_end=list(color_end), count=count, life=list(life), delay=delay, blend='Blend',
        billboard='DirectionalBillboard', spawn=dict(shape='Sphere', radius=[.05, .2], rot_x=[-180, 180], rot_y=[90, 90]),
        travel=dict(end=[0, list(reach), 0], easing='EaseOutQuartic'),
        scale_start=[size, [size * stretch, size * stretch * 1.6], 1], scale_end=[size * .3, size * stretch * .4, 1],
        easing='EaseInQuadratic', forces=[dict(type='Gravity', gravity=[0, -gravity, 0])], fade_in=0, fade_out=4) | kw


def puffs(name, color, count, size, life, delay, rise=.012, spread=.5, texture='T_Smoke02', **kw):
    """Painted smoke that lifts, swells and tears apart."""
    return sprite(name, texture, color, color_end=fade(color), count=count, life=list(life), delay=delay, blend='Blend',
        position=[[-spread, spread], [-spread * .6, spread * .6], 0], velocity=[[-.004, .004], [rise * .6, rise * 1.4], 0],
        rotation=[0, 0, [-180, 180]], spin=[0, 0, [-1.2, 1.2]], size=list(size), size_end=[s * 1.6 for s in size],
        easing='EaseOutCubic', alpha_texture='T_NoiseTile01', cutoff=dict(start=0, end=.8, easing='EaseInQuadratic'),
        fade_in=2, fade_out=8) | kw


def ground_ring(name, color, size=1.0, life=14, delay=0, thickness=.22, squash=52, **kw):
    """Shock wave lying on the ground, seen from the game's tilted camera."""
    return dict(name=name, renderer='Ring', color=list(color), life=life, delay=delay, billboard='Fixed', rotation=[-squash, 0, 0],
        blend='Blend', ring=dict(vertices=64, outer=[1, 0], inner=dict(start=[1 - thickness, 0], end=[.97, 0]), center_ratio=.7,
            outer_color=fade(color, color[3] // 2), center_color=list(color), inner_color=fade(color)),
        size=size, size_curve=[[0, .15], [35, .75], [100, 1]], fade_in=0, fade_out=life * .6) | kw
