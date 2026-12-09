#!/usr/bin/env python3
"""Draw a schematic of runtime trace coordinates; not a screenshot or terrain map."""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans"


def preview(source, target):
    zone, result, *raw = source.read_text(encoding="utf-8").splitlines()
    points = [tuple(float(c) * 100 for c in row.split("\t")) for row in raw]
    if not 2 <= len(points) <= 12 or any(not (0 <= x <= 100 and 0 <= y <= 100) for x, y in points):
        raise ValueError("Unexpected bounded route")
    image = Image.new("RGB", (920, 585), "#0b1019")
    draw = ImageDraw.Draw(image)
    def text(x, y, value, size=16, color="#e7effa", bold=False, anchor="lt"):
        font = ImageFont.truetype(FONT + ("-Bold" if bold else "") + ".ttf", size)
        draw.text((x,y),value,font=font,fill=color,anchor=anchor)
    draw.rounded_rectangle((24,22,896,550),radius=16,fill="#141d2c",outline="#3c4d68")
    text(47,44,"Tu Farmeo Forever  /  Materiales",13,"#a1b2cb",True)
    text(47,70,f"Mena de hierro · {zone}",25,bold=True)
    text(47,108,"Primer tramo del recorrido documentado",16,"#65dac4")
    left, top, right, bottom = 68,157,853,473
    draw.rectangle((left,top,right,bottom),fill="#0e1824",outline="#4e6078")
    lo_x, hi_x = min(x for x,_ in points), max(x for x,_ in points)
    lo_y, hi_y = min(y for _,y in points), max(y for _,y in points)
    lo_x, hi_x = max(0,int(lo_x)-4), min(100,int(hi_x)+5)
    lo_y, hi_y = max(0,int(lo_y)-4), min(100,int(hi_y)+5)
    def project(point):
        x, y = point
        return (left + (x-lo_x)/(hi_x-lo_x)*(right-left),
                top + (y-lo_y)/(hi_y-lo_y)*(bottom-top))
    for x in range((lo_x//2+1)*2,hi_x,2):
        px,_ = project((x,lo_y));draw.line((px,top,px,bottom),fill="#203344")
        text(px,bottom+4,f"{x}%",12,"#9bacc1",anchor="mt")
    for y in range((lo_y//2+1)*2,hi_y,2):
        _,py = project((lo_x,y));draw.line((left,py,right,py),fill="#203344")
        text(left-5,py,f"{y}%",12,"#9bacc1",anchor="rm")
    projected = list(map(project,points))
    draw.line(projected,fill="#426e75",width=3)
    for i,(x,y) in enumerate(projected):
        radius = 11 if i==0 else 9 if i==len(points)-1 else 6
        draw.ellipse((x-radius,y-radius,x+radius,y+radius),fill="#ffe297" if i==0 else "#65dac4",
                     outline="#152536",width=2)
    text(48,511,result,17,"#65dac4",True)
    text(645,511,f"●  Inicio: {points[0][0]:.1f}, {points[0][1]:.1f}",16,"#ffe297",True)
    text(48,562,"Esquema con dimensiones de prueba. Puntos históricos, no nodos activos ni terreno validado.",13,"#a9b8cf")
    image.save(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("target",type=Path)
    args=parser.parse_args()
    preview(args.source,args.target)
