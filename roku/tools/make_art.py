"""Generate the preview's original low-poly room art. Requires Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

out = Path(__file__).resolve().parents[1] / "app" / "images"
out.mkdir(parents=True, exist_ok=True)
img = Image.new("RGB", (1280, 720), "#142039")
draw = ImageDraw.Draw(img)
draw.polygon([(0,0),(1280,0),(900,195),(380,195)], fill="#273450")
draw.polygon([(0,0),(380,195),(380,428),(0,650)], fill="#222e44")
draw.polygon([(1280,0),(900,195),(900,428),(1280,650)], fill="#1c283e")
draw.rectangle((380,195,900,428), fill="#303752")
draw.polygon([(0,720),(0,650),(380,428),(900,428),(1280,650),(1280,720)], fill="#252b39")
for i in range(-6, 7):
    draw.line([(640+i*27,428),(640+i*179,720)], fill="#343751", width=2)
for y in [453,486,532,594,670]:
    spread = 260 + (y-428)*1.8
    draw.line([(640-spread,y),(640+spread,y)], fill="#363a50", width=2)
for y in [288,390,492]:
    draw.line([(0,y+55),(380,int(255+(y-288)*0.45))], fill="#7c574a", width=7)
    draw.line([(900,int(255+(y-288)*0.45)),(1279,y+55)], fill="#7c574a", width=7)
draw.rectangle((0,526,1280,720), fill="#111a2c")
draw.rectangle((0,526,1280,529), fill="#795948")
draw.rounded_rectangle((372,38,908,98), radius=12, fill="#122139", outline="#EABF73", width=2)
draw.text((640,68), "RETRO RENTAL", font=ImageFont.truetype("DejaVuSans-Bold.ttf", 34), fill="#F6D494", anchor="mm")
img.save(out / "store.jpg", quality=86, optimize=True)

img.resize((720, 480), Image.Resampling.LANCZOS).save(out / "splash-sd.jpg", quality=86, optimize=True)
for name, width, height in [("icon-hd.jpg", 290, 218), ("icon-fhd.jpg", 540, 405)]:
    icon = Image.new("RGB", (width, height), "#142039")
    draw = ImageDraw.Draw(icon)
    margin = round(width * 0.10)
    draw.rounded_rectangle((margin, margin, width-margin, height-margin), radius=round(width*0.06), fill="#243650", outline="#EABF73", width=round(width*0.014))
    font = ImageFont.truetype("DejaVuSans-Bold.ttf", round(width*0.107))
    draw.text((width//2, round(height*0.39)), "RETRO", font=font, fill="#F6D494", anchor="mm")
    draw.text((width//2, round(height*0.60)), "RENTAL", font=font, fill="#F6D494", anchor="mm")
    icon.save(out / name, quality=88, optimize=True)
