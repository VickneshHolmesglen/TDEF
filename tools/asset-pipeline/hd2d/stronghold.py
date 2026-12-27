"""Build the painted game textures from source. Run from the project root."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps, ImageColor
import re
from shutil import copyfile
from generate_ui_skin import main as skin

ART = Path("assets/art")
SOURCE = Path("assets/source")
# Low meadow, summit, trail, canopy, shaded leaves, water
PALETTES = {
    "sanctuary_town": "698348 c9ce82 eac28c 97b460 2c6155 347ba0",
    "the_gap": "838342 dacc71 f5bf78 789258 1d4855 26769e",
    "the_foothills": "a0703f e9be73 f7cc99 bd8638 714634 4489ab",
    "the_hollow": "395d57 93ae89 dfb983 769680 263f49 407ca1",
    "the_narrows": "426c61 a6b579 ebc68c 7c9f61 244c48 23688d",
    "the_ashfields": "6d5750 b39883 e3be91 9f7450 493c3a 486574",
    "the_broodwarrens": "634234 b88751 e6b57d 90783f 4b392d 496d6e",
    "the_coilmarsh": "44604b 93a85c d8b579 87a754 294d40 367777",
    "the_duskwood": "274945 738867 d4ae7e 577b60 1f3645 315575",
    "the_mirefen": "535731 9c9e5c cda979 869047 354730 446d63",
    "the_riftgate": "494554 9091aa d8c6af 747993 333954 485e90",
    "the_shardplain": "728b8e bdd6cc f2debd 8eafa3 38576b 477fa9",
    "the_twinpass": "546e4f acc37c e8c895 719455 2d5141 407fa5",
}

def profiles():
    for key, ramp in PALETTES.items():
        f = Path('assets/data/hd2d') / (key + '_scenery.tres')
        data = f.read_bytes()
        for field, value in zip(('tier_low','tier_high','lane','leaf_top','leaf_bottom','water'),ramp.split()):
            rgb = ImageColor.getrgb('#'+value)
            prefix = ('painted_'+field+' = Color(').encode()
            values = ', '.join(f'{c/255:.4f}' for c in rgb).encode()
            data,n = re.subn(re.escape(prefix)+rb'[^,]+, [^,]+, [^,]+, ',prefix+values+b', ',data)
            assert n == 1, (key,field)
        f.write_bytes(data)

def output(texture, dest):
    with Image.open(dest) as old:
        assert old.size == texture.size, dest
    texture.save(dest, compress_level=8)

def paw(canvas):
    # Enamel guild medallion in the left foreground, clear of the doorway.
    x,y,r = 52,51,44
    mark = Image.new('RGBA',(104,104))
    d = ImageDraw.Draw(mark)
    for rad,col in [(r,'#261e24'),(40,'#edbb61'),(34,'#69452c'),(31,'#1d3851')]:
        d.ellipse((x-rad,y-rad,x+rad,y+rad),fill=col)
    for a,b in [(33,47),(45,36),(59,36),(71,47)]:
        d.ellipse((a-5,b-7,a+5,b+6),fill='#ffe3a1')
    d.rounded_rectangle((39,51,65,69),8,fill='#ffe3a1')
    l,t,right,bottom=canvas.getbbox()
    size=round(min(right-l,bottom-t)*.23)
    canvas.alpha_composite(mark.resize((size,size),Image.Resampling.LANCZOS),(l+size//4,bottom-size-2))

def painted():
    # Restore lost painted material detail. Retain alpha registration of equipment,
    # clips and stacked tower parts. Fit town art to its existing progression.
    root=SOURCE/'painted'
    for src in sorted(root.rglob('*.png')):
        rel=src.relative_to(root)
        if rel.parts[0]=='monsters' or src.stem=='overview_background':
            continue
        dest=ART/rel
        with Image.open(src) as im:
            tex=im.convert('RGBA')
        if rel.parent.as_posix()=='sanctuary/town':
            tier=int(src.stem[-1])
            size=tex.size
            share=[0,.55,.66,.77,.88,1][tier]
            building=ImageOps.contain(tex.crop(tex.getbbox()),tuple(round(n*share) for n in size),Image.Resampling.LANCZOS)
            tex=Image.new('RGBA',size)
            tex.alpha_composite(building,((size[0]-building.width)//2,size[1]-building.height))
        if src.stem.startswith(('habitat_tier','menagerie_tier')):
            paw(tex)
        if rel.parts[0] in ('items','characters','species','towers'):
            # Quantise colour at the presentation scale, never the opacity map.
            # Keep the original registration grid for sockets and equipment.
            alpha=tex.getchannel('A')
            original=tex.size
            limit={'items':192,'characters':448,'species':320,'towers':288}[rel.parts[0]]
            tex.thumbnail((limit,limit),Image.Resampling.LANCZOS)
            tex=tex.convert('RGB').quantize(160,method=Image.Quantize.FASTOCTREE,
                dither=Image.Dither.NONE).convert('RGB').resize(original,Image.Resampling.NEAREST)
            tex.putalpha(alpha)
            tex.paste((0,0,0,0),mask=alpha.point(lambda v: 255 if v==0 else 0))
        output(tex,dest)

def creatures():
    raw=SOURCE/'3d/units/monsters'
    for src in sorted(raw.glob('*_f00.png')):
        name=src.stem[:-4]
        if 'boss' in name or name in ('hero_warden','iron_colossus_elite'):
            continue
        folder=ART/'monsters'
        atlas=folder/(name+'_locomotion.png')
        dims=Image.open(atlas).size
        renders=raw.parent/'stronghold' if name in ('goblin_mender','goblin_drummer','goblin_runner','shade_stalker') else raw
        frames=[Image.open(renders/f'{name}_f{i:02d}.png').convert('RGBA') for i in range(5)]
        assert dims[0]%5==0
        boxes=[f.getbbox() for f in frames]
        bounds=tuple(op(v) for op,v in zip((min,min,max,max),zip(*boxes)))
        sheet=Image.new('RGBA',dims)
        w,h=dims[0]//5,dims[1]
        for i,f in enumerate(frames):
            tile=ImageOps.contain(f.crop(bounds),(w-4,h-4),Image.Resampling.LANCZOS)
            sheet.alpha_composite(tile,(i*w+(w-tile.width)//2,h-tile.height-2))
        output(sheet,atlas)
        still=folder/(name+'.png')
        plate=Image.new('RGBA',Image.open(still).size)
        f=frames[0] if renders!=raw else Image.open(raw/(name+'_still.png')).convert('RGBA')
        cut=ImageOps.contain(f.crop(f.getbbox()),plate.size,Image.Resampling.LANCZOS)
        plate.alpha_composite(cut,((plate.width-cut.width)//2,plate.height-cut.height))
        output(plate,still)

if __name__=='__main__':
    profiles()
    skin()
    copyfile(SOURCE/'reference/sanctuary_dusk.png',ART/'main_menu/background.png')
    creatures()
    painted()
