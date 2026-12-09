#!/usr/bin/env python3
"""Render the fixture for MaterialsUI. The PNG is illustrative, not a WoW screenshot."""
import argparse
import csv
import pathlib
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans"
DEFAULT = "#e3e9f2"
TEXT_SIZE = {"GameFontHighlightSmall":10, "GameFontHighlightLarge":18, "GameFontHighlight":13}
ICON_FALLBACK = "#dba964"


def color(v, fallback):
    if not v:
        return fallback
    return tuple(min(255, max(0, int(float(x)*255))) for x in v.split(",")[:3])


def render(source, target, canvas_width, canvas_height, icons_dir):
    im=Image.new("RGB",(canvas_width,canvas_height),"#080d15")
    d=ImageDraw.Draw(im)
    warnings=[]
    def box(x,y,w,h,fill,border=None,r=4):
        if w>=1 and h>=1:
            d.rounded_rectangle((x,y,x+w,y+h), radius=r, fill=fill, outline=border)
    def fitted(txt,x,y,cap,px,fg,bold=False,center=False):
        font=ImageFont.truetype(FONT+("-Bold" if bold else "")+".ttf",max(8,int(px)))
        if d.textlength(txt,font)>cap:
            warnings.append(txt)
            while txt and d.textlength(txt+"…",font)>cap:
                txt=txt[:-1]
            txt=txt.rstrip()+"…"
        d.text((x,y),txt,fill=fg,font=font,anchor="mt" if center else "lt")
    panel=None
    for kind,x,y,w,h,s,template,c,tex,label,justify,state in csv.reader(source.open(),delimiter="\t"):
        x,y,w,h,s=map(float,(x,y,w,h,s))
        if kind=="Panel":
            panel=(x,y,w,h)
            box(x,y,w,h,color(c,"#111824"),"#495870",7)
        elif kind=="Texture" and (c or tex):
            if tex:
                icon=tex.split("\\")[-1].lower()
                icon_path=icons_dir/(icon+".jpg") if icons_dir else None
                if icon_path and icon_path.exists():
                    with Image.open(icon_path) as f:
                        im.paste(f.convert("RGB").resize((int(w),int(h))),(int(x),int(y)))
                else:
                    box(x,y,w,h,"#2e3441",ICON_FALLBACK)
                    fitted("◆",x+w/2,y+h*.30,w,11*s,ICON_FALLBACK,center=True)
            else:
                box(x,y,w,h,color(c,"#1d2636"),r=min(6,h/2))
        elif kind=="EditBox":
            box(x,y,w,h,"#101726","#43516b")
            if label:
                fitted(label,x+8*s,y+6*s,w-15*s,11*s,DEFAULT)
        elif kind=="Button" and (label or template=="UIPanelCloseButton"):
            if template=="UIPanelCloseButton" and panel:
                px,py,pw,ph=panel
                fitted("×",px+pw-15*s,py+8*s,17*s,15*s,"#a5b1c5",center=True)
            else:
                box(x,y,w,h,"#2e3d54" if state=="disabled" else "#172233","#334359")
                fitted(label,x+w/2,y+7*s,w-8*s,11*s,"#bbc8d6" if state=="disabled" else DEFAULT,center=True)
        elif kind=="Label" and label:
            fs=TEXT_SIZE.get(template,13)
            fitted(label,x+w/2 if justify=="CENTER" else x,y,w,fs*s,color(c,DEFAULT),fs>=13,justify=="CENTER")
    if panel:
        px,py,pw,ph=panel
        caption="Vista ilustrativa de los controles. Precios y dimensiones de zona de prueba; no es una captura del juego."
        fitted(caption,px,min(canvas_height-13,py+ph+12),pw,10,"#9eacc1")
    im.save(target)
    for w in dict.fromkeys(warnings):
        print("Possible text truncation:", w)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=pathlib.Path)
    p.add_argument("target",type=pathlib.Path)
    p.add_argument("--width",type=int,default=1024)
    p.add_argument("--height",type=int,default=768)
    p.add_argument("--icons-dir",type=pathlib.Path)
    a=p.parse_args()
    render(a.source,a.target,a.width,a.height,a.icons_dir)
