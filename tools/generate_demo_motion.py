from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
import math,subprocess
P=Path(__file__).resolve().parents[1]
out=P/'android-plugin/demo'
font='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
f=lambda n:ImageFont.truetype(font,n)
W,H=480,270
titles=['A Night at Retro Rentals','The Neon Ticket','Closing Time']
colors=['#e9bd6d','#e58cbb','#6fe0d3','#a78ded','#f5e6c9']
for index,title in enumerate(titles):
 cmd=['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','12','-i','-','-f','lavfi','-i','anullsrc=r=44100:cl=stereo','-t','60','-c:v','libx264','-preset','fast','-crf','30','-pix_fmt','yuv420p','-c:a','aac','-b:a','32k','-movflags','+faststart',str(out/f'demo{index+1}.mp4')]
 p=subprocess.Popen(cmd,stdin=subprocess.PIPE)
 for n in range(720):
  t=n/12; im=Image.new('RGB',(W,H),'#101d32');d=ImageDraw.Draw(im)
  # Independent animated original scenes; no third-party film frames or music.
  d.rectangle((0,0,W,34),fill='#192a45');d.text((240,17),'RETRO RENTALS  •  ORIGINAL DEMO',font=f(14),fill='#e9bd6d',anchor='mm')
  if index==0:
   shift=int((t*12)%64)
   for j in range(-1,9):
    x=j*64-shift
    d.rectangle((x,54,x+59,211),fill='#302a48',outline='#815879',width=2)
    for y in (65,116,167):
     for k in range(5):
      xx=x+4+k*11;col=colors[(j+y+k)%len(colors)]
      d.rectangle((xx,y,xx+8,y+37),fill=col)
      d.line((xx+1,y+27,xx+7,y+27),fill='#182a40')
     d.rectangle((x+1,y+39,x+58,y+44),fill='#d29b78')
   d.rectangle((0,216,W,238),fill='#453757')
  elif index==1:
   x=int(240+105*math.sin(t/5));y=int(133+31*math.cos(t/4))
   for rad in (110,90,70):
    d.ellipse((x-rad,y-rad,x+rad,y+rad),outline=colors[(rad//20+int(t/7))%len(colors)],width=2)
   d.rounded_rectangle((x-92,y-45,x+92,y+45),radius=12,fill='#e9bd6d',outline='#fdf2d4',width=3)
   d.line((x+47,y-38,x+47,y+38),fill='#332645',width=2)
   d.text((x-18,y-6),'VIDEO',font=f(22),fill='#1c2843',anchor='mm');d.text((x-18,y+18),'RENTAL',font=f(15),fill='#1c2843',anchor='mm')
  else:
   for j in range(12):
    x=j*43+4;h=38+(j*37)%93
    d.rectangle((x,216-h,x+35,216),fill='#273953')
    for y in range(216-h+8,209,16):
     if (j+y+int(t/4))%3: d.rectangle((x+7,y,x+13,y+6),fill=colors[(j+int(t/8))%len(colors)])
   d.ellipse((190,53,290,153),outline='#e9bd6d',width=4)
   a=t*math.tau/60;d.line((240,103,240+35*math.sin(a),103-35*math.cos(a)),fill='#e9bd6d',width=4)
   d.text((240,179),'CLOSING TIME',font=f(22),fill='#e58cbb',anchor='mm')
  if t<5 or t>55:
   d.rounded_rectangle((46,86,434,182),radius=10,fill='#101d32',outline='#e9bd6d',width=3)
   d.text((240,118),title,font=f(21),fill='#f5e6c9',anchor='mm')
   d.text((240,152),'A RETRO RENTALS ORIGINAL',font=f(13),fill='#e9bd6d',anchor='mm')
  d.rectangle((0,238,W,H),fill='#192a45')
  d.text((14,253),'SAMPLE '+str(index+1),font=f(12),fill='#e9bd6d',anchor='lm')
  d.text((466,253),f'00:{int(t):02d} / 01:00',font=f(12),fill='#f5e6c9',anchor='rm')
  d.rectangle((0,268,int(W*t/60),269),fill='#e9bd6d')
  p.stdin.write(im.tobytes())
 p.stdin.close()
 if p.wait()!=0: raise RuntimeError('encoding failed')
