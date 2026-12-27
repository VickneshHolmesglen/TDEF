"""Build the illustrated material layers. Git supplies the original masks and plates.
Run from the root after stronghold.py. Never sample a previous pass's output.
"""
from pathlib import Path
import io, subprocess
import numpy as np
from PIL import Image, ImageColor, ImageOps, ImageFilter
from stronghold import ART,SOURCE,output

BASE='54c6fa272b7973df44c5fffcbee976315aa895a6'
def original(path):
    raw=subprocess.check_output(['git','-c','safe.directory='+Path.cwd().as_posix(),'show',
                                 BASE+':'+path.as_posix()],stderr=subprocess.DEVNULL)
    return Image.open(io.BytesIO(raw))

def rgb(code):
    return np.array(ImageColor.getrgb('#'+code),dtype=np.float32)

def field(w,h,cols,rows,rng):
    # Seamless cubic sampling with a periodic gutter on every side.
    cells=rng.uniform(-1,1,(rows,cols)).astype('float32')
    tile=Image.fromarray(np.tile(cells,(3,3)))
    return np.asarray(tile.resize((w,h),Image.Resampling.BICUBIC,box=(cols,rows,2*cols,2*rows)))

def tower(path):
    w,h=Image.open(path).size
    rng=np.random.default_rng(372+sum(path.name.encode()))
    y,x=np.mgrid[:h,:w]
    k=path.stem
    base={'stone':'988776','stone_lite':'ceb898','stone_dark':'494351',
          'iron':'3a4961','wood':'76442a','brass':'b57535','gold':'e9ae43',
          'pennant':'275085','leaf':'cd9836','amber':'ec9733','flame':'ffce66',
          'ice':'b5d9f7','rune':'88dafa'}[k]
    fine=field(w,h,45,52,rng)
    wash=field(w,h,7,6,rng)
    pigment=wash*7+fine*3
    if k.startswith('stone'):
        row=y//64
        u=(x+row%2*64+fine*1.2)%128
        v=(y+fine*1.1)%64
        pigment+=np.where((u<2)|(v<2),-34,np.where((u<4)|(v<5),16,0))
        pigment+=np.floor(3*field(w,h,11,17,rng))*3
    elif k=='wood':
        phase=x*2*np.pi/16+wash*2
        pigment+=np.sin(phase)*7+field(w,h,55,3,rng)*13
        pigment-=((x%64)<2)*23
    elif k=='pennant':
        pigment+=6*np.sin(x*np.pi/32)+((y%4)==0)*4
    elif k in ('gold','brass','iron'):
        pigment+=field(w,h,4,82,rng)*6+np.maximum(0,field(w,h,5,5,rng)-.4)*34
    else:
        pigment+=np.floor(field(w,h,5,5,rng)*4)*4
    data=np.clip(rgb(base)+pigment[...,None],0,255).astype('uint8')
    output(Image.fromarray(data).convert('RGBA'),path)

def finish(path):
    rel=path.relative_to(ART)
    group=rel.parts[0]
    k=path.stem
    src=original(path)
    # Protect the original cutout, including one-pixel equipment edges.
    alpha=src.getchannel('A') if 'A' in src.getbands() else None
    im=src.convert('RGB')
    ink,light,weight='16253b','ffda97',.22
    if group=='tarot':
        # Three inks for each family of major arcana.
        if k in ['the_moon','the_star','the_high_priestess','the_hermit','temperance']:
            ink,light,weight='102440','c5e5ff',.56
        elif k in ['death','the_tower','the_devil','the_hanged_man','judgement']:
            ink,light,weight='281920','ff9e54',.42
        else:
            ink,light,weight='262039','ffe192',.32
    elif group in ('items','characters'):
        if k.startswith('ascendant'):
            ink,light,weight='362847','ffe196',.40
        elif k.startswith('steelwrought'):
            ink,light,weight='13263e','d9ebff',.48
        elif k.startswith('riftrunner'):
            ink,light,weight='1b2946','94cdf7',.45
    elif group=='ui':
        if k.startswith('mission_card'):
            # The cream glyph and black key are a UI contract.
            mask=im.getchannel('R')
            im=ImageOps.colorize(mask,'black','#ddd4b0',blackpoint=12,whitepoint=218)
            weight=0
        elif k.startswith('tab_'):
            ink,light,weight='0d2038','fff0be',.75
    elif group=='main_menu':
        ink,light,weight='101f38','fff0be',.44
    elif group in ('terrain','hd2d','props'):
        weight=.13 if group=='hd2d' else .24
        if 'hollow' in k or 'narrows' in k or 'spawn' in k:
            ink,light='112843','d7ecf5'
        elif 'foothills' in k:
            ink,light='482745','ffce82'
    if weight:
        value=im.convert('L')
        glaze=ImageOps.colorize(value,'#'+ink,'#'+light)
        im=Image.blend(im,glaze,weight)
        if group in ('tarot','items','towers3d','terrain','props'):
            im=im.filter(ImageFilter.UnsharpMask(radius=1.8,percent=52,threshold=5))
    if alpha is not None:
        im.putalpha(alpha)
    output(im,path)

def build():
    for p in sorted(ART.rglob('*.png')):
        rel=p.relative_to(ART)
        group=rel.parts[0]
        if group=='units3d' or rel.as_posix()=='main_menu/background.png':
            continue
        if group=='monsters':
            if 'boss' in p.stem or p.stem=='iron_colossus_elite':
                output(Image.open(SOURCE/'painted'/rel),p)
            continue
        if (SOURCE/'painted'/rel).exists() and p.stem!='overview_background':
            continue
        if p.parent.name=='textures' and group=='towers3d':
            tower(p)
        else:
            finish(p)
    iron=ART/'monsters/iron_colossus_elite.png'
    sheet=Image.open(iron)
    output(sheet.crop((0,0,sheet.width//5,sheet.height)),iron.with_name('iron_colossus_elite_idle.png'))

if __name__=='__main__':
    build()
