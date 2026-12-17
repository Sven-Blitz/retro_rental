"""Render an original 9-second, silent lobby CRT loop (FFmpeg with libtheora)."""

from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
filters = [
    "drawbox=x=7:y=7:w=242:h=130:color=0x254974:t=2",
    "drawbox=x=12:y=13:w=232:h=7:color=0xf0bd56:t=fill",
    "drawbox=x=12:y=113:w=232:h=17:color=0x254974:t=fill",
    "drawtext=font=DejaVu Sans Mono:text='RR  •  LOBBY CHANNEL':fontsize=10:fontcolor=0xefe9d0:x=(w-tw)/2:y=116",
    "drawtext=font=DejaVu Sans Mono:text='RETRO RENTAL':fontsize=24:fontcolor=0xffdf86:x=(w-tw)/2:y=44:enable='lt(t,3)'",
    "drawtext=font=DejaVu Sans Mono:text='MOVIE NIGHT STARTS HERE':fontsize=11:fontcolor=0x82d8ce:x=(w-tw)/2:y=77:enable='lt(t,3)'",
    "drawtext=font=DejaVu Sans Mono:text='TRAILER TV':fontsize=25:fontcolor=0xffdf86:x=(w-tw)/2:y=44:enable='gte(t,3)*lt(t,6)'",
    "drawtext=font=DejaVu Sans Mono:text='SELECT TO BROWSE PREVIEWS':fontsize=10:fontcolor=0x82d8ce:x=(w-tw)/2:y=77:enable='gte(t,3)*lt(t,6)'",
    "drawtext=font=DejaVu Sans Mono:text='BE KIND':fontsize=27:fontcolor=0xffdf86:x=(w-tw)/2:y=43:enable='gte(t,6)'",
    "drawtext=font=DejaVu Sans Mono:text='REWIND':fontsize=15:fontcolor=0x82d8ce:x=(w-tw)/2:y=77:enable='gte(t,6)'",
    "drawgrid=w=256:h=3:t=1:c=black@0.16",
    "drawtext=font=DejaVu Sans Mono:text='_':fontsize=11:fontcolor=0x82d8ce:x=228:y=115:enable='lt(mod(t,1),0.5)'",
]
subprocess.run(
    ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi",
     "-i", "color=c=0x112039:s=256x144:r=12:d=9", "-vf", ",".join(filters),
     "-an", "-pix_fmt", "yuv420p", "-c:v", "libtheora", "-q:v", "6",
     str(ROOT / "assets" / "lobby_promo.ogv")], check=True,
)
