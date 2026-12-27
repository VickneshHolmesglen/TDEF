"""Sanctuary brasswork. Preserve two-pixel grid and existing nine-slice insets."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[3] / 'assets/ui/skin'
INK = '#0b111d'
LIGHT = '#ffe6a0'
GOLD = '#d59e4d'

def emit(name, im):
    out = OUT / (name + '.png')
    size = (im.width * 2, im.height * 2)
    if out.exists():
        assert Image.open(out).size == size
    im.resize(size, Image.Resampling.NEAREST).save(out)

def plate(name, top, foot, rim, alpha=255):
    panel = name.startswith('panel')
    n = 24 if panel else 16
    im = Image.new('RGBA', (n,n))
    d = ImageDraw.Draw(im)
    def edge(i, c):
        d.rounded_rectangle((i,i,n-i-1,n-i-1), radius=max(0,3-i), outline=c)
    for y in range(1,n-1):
        t = round(y/(n-1)*6)/6
        rgb = tuple(round(a+(b-a)*t) for a,b in zip(top,foot))
        d.line((1,y,n-2,y),fill=rgb+(alpha,))
    edge(0, INK)
    edge(1, rim)
    pressed = name in ('inset','button_pressed')
    disabled = name == 'button_disabled'
    if not disabled:
        d.line((3,2,n-4,2),INK if pressed else '#60728a')
        d.line((3,n-3,n-4,n-3),rim if pressed else INK)
        if panel:
            edge(4,'#455366')
        if name == 'button_active':
            d.line((3,n-3,n-4,n-3), LIGHT)
        for x,sx in ((1,1),(n-2,-1)):
            for y,sy in ((1,1),(n-2,-1)):
                d.point((x,y),INK)
                d.point((x+sx,y+sy), LIGHT if panel or name=='button_hover' else rim)
                if panel or name in ('button_active','button_hover'):
                    d.line((x+sx,y+2*sy,x+2*sx,y+sy),GOLD)
    emit(name,im)

def main():
    plate('panel',(38,56,80),(14,24,40),GOLD,239)
    plate('panel_solid',(38,56,80),(14,24,40),GOLD)
    plate('inset',(7,14,27),(19,31,47),'#75624b',240)
    plate('button_normal',(46,66,90),(21,34,52),'#ae8451')
    plate('button_hover',(62,87,111),(28,48,72),LIGHT)
    plate('button_pressed',(9,19,34),(35,51,68),GOLD)
    plate('button_disabled',(40,46,54),(30,34,43),'#5f646c',216)
    plate('button_active',(128,76,27),(81,44,20),LIGHT)
    f = Image.new('RGBA',(16,16))
    d = ImageDraw.Draw(f)
    d.rounded_rectangle((0,0,15,15),3,outline=INK)
    d.rounded_rectangle((1,1,14,14),2,outline=LIGHT)
    for x in (2,13):
        for y in (2,13):
            d.point((x,y),'white')
    emit('focus',f)
    for name,rows in [('bar_fill',[224,255,242,234,234,230,210,176]),
                      ('bar_back',['#786047','#070e19','#101929','#101929','#101929','#101929','#19273b','#a18960'])]:
        b = Image.new('RGBA',(8,8))
        for i,v in enumerate(rows):
            ImageDraw.Draw(b).line((0,i,7,i), (v,v,v) if isinstance(v,int) else v)
        emit(name,b)
    div = Image.new('RGBA',(24,5))
    d = ImageDraw.Draw(div)
    d.line((0,2,23,2),'#a77840')
    d.polygon([(8,2),(11,0),(12,0),(15,2),(12,4),(11,4)],GOLD)
    d.line((10,2,13,2),LIGHT)
    emit('divider',div)

if __name__ == '__main__':
    main()
