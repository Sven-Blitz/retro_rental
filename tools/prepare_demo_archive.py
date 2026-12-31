"""Download only the explicitly reviewed public-domain source files, verify silent media, and bundle full shorts."""
import argparse, concurrent.futures, hashlib, json, os, subprocess, tempfile
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = json.loads((ROOT / "tools/demo_archive_sources.json").read_text())
CACHE = Path(os.environ.get("RR_ARCHIVE_CACHE", "/tmp/rr-archive-cache"))
ATLAS = ROOT / "assets/demo/poster_atlas.png"
MEDIA = ROOT / "android-plugin/demo"
UA = "RetroRentalDemo/1.0 (https://github.com/Sven-Blitz/retro_rental)"
W, H, COLS = 144, 216, 10

def download(item):
    name = item["file"].replace(" ", "_")
    h = hashlib.md5(name.encode()).hexdigest()
    url = f"https://upload.wikimedia.org/wikipedia/commons/{h[0]}/{h[:2]}/{quote(name)}"
    CACHE.mkdir(parents=True, exist_ok=True)
    target = CACHE / (h + Path(name).suffix)
    if not target.exists():
        temp = target.with_suffix(target.suffix + ".part")
        subprocess.run(["curl", "--fail", "--location", "--retry", "3", "--retry-delay", "15",
                        "--connect-timeout", "20", "--max-time", "600", "--silent", "--show-error",
                        "--user-agent", UA, url, "-o", str(temp)], check=True)
        temp.replace(target)
    return target

def probe(path):
    return json.loads(subprocess.check_output(["ffprobe","-v","error","-show_streams","-show_format","-of","json",str(path)]))

def film(item):
    source=download(item)
    with source.open("rb") as file:
        assert hashlib.file_digest(file, "sha256").hexdigest() == item["sha256"], f"Archival edition changed: {item['title']}"
    info=probe(source)
    assert all(s["codec_type"] == "video" for s in info["streams"]), f"Unexpected non-video stream: {item['title']}"
    dur=float(info["format"]["duration"])-float(info["format"].get("start_time",0))
    assert abs(dur-item["duration_seconds"]) < 5, (item['title'],dur)
    out=MEDIA / f"rr_classic_{item['index']}.mp4"
    subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(source),"-map","0:v:0",
                    "-vf","scale=-2:240","-c:v","libx264","-preset","fast","-crf","27","-maxrate","230k",
                    "-bufsize","460k","-pix_fmt","yuv420p","-an","-movflags","+faststart",str(out)],check=True)
    output=probe(out)
    assert abs(float(output["format"]["duration"])-dur)<2 and output["streams"][0]["codec_name"]=="h264"
    print(f"Verified full silent film {item['title']}: {dur:.1f}s, {out.stat().st_size/1e6:.1f} MB",flush=True)
    return out

def frame(item, path):
    with tempfile.TemporaryDirectory() as tmp:
        still=Path(tmp)/"frame.png"
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-ss",str(item["frame_seconds"]),"-i",str(path),"-frames:v","1",str(still)],check=True)
        return Image.open(still).convert("RGB").copy()

def cover(item, img):
    img=ImageOps.exif_transpose(img).convert("RGB")
    canvas=Image.new("RGB",(W,H),"#171821")
    # Keep the entire original image. Landscape stills use a title treatment rather than stretching.
    if img.width/img.height > 0.85:
        pic=ImageOps.contain(img,(W-10,132),Image.Resampling.LANCZOS)
        canvas.paste(pic,((W-pic.width)//2,8+(132-pic.height)//2))
        d=ImageDraw.Draw(canvas)
        font=ImageFont.truetype("DejaVuSans-Bold.ttf",14)
        lines=[]; line=""
        for word in item["title"].split():
            candidate=(line+" "+word).strip()
            if line and d.textlength(candidate,font=font)>W-12:
                lines.append(line); line=word
            else: line=candidate
        if line: lines.append(line)
        y=145
        for line in lines[:3]:
            d.text((W//2,y),line,fill="#eee0c6",font=font,anchor="mt");y+=16
        d.text((W//2,208),str(item["year"]),fill="#d9b571",font=ImageFont.truetype("DejaVuSans.ttf",10),anchor="mb")
    else:
        pic=ImageOps.contain(img,(W,H),Image.Resampling.LANCZOS)
        canvas.paste(pic,((W-pic.width)//2,(H-pic.height)//2))
    return canvas

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--films-only",action="store_true")
    args=parser.parse_args()
    # Download exactly these five video-only archival editions. No modern scores.
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as workers:
        movies=list(workers.map(film,MANIFEST["films"]))
    if not args.films_only:
        global Image, ImageOps, ImageDraw, ImageFont
        from PIL import Image, ImageOps, ImageDraw, ImageFont
        atlas=Image.open(ATLAS).convert("RGB")
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as workers:
            sources=list(workers.map(download,MANIFEST["artwork"]))
        for item,source in zip(MANIFEST["artwork"],sources):
            with source.open("rb") as stream:
                assert hashlib.file_digest(stream, "sha256").hexdigest() == item["sha256"], f"Artwork changed: {item['title']}"
            with Image.open(source) as img:
                atlas.paste(cover(item,img),(item["index"]%COLS*W,item["index"]//COLS*H))
        art_indices={item["index"] for item in MANIFEST["artwork"]}
        for item,path in zip(MANIFEST["films"],movies):
            if item["index"] not in art_indices:
                atlas.paste(cover(item,frame(item,path)),(item["index"]%COLS*W,item["index"]//COLS*H))
        atlas.save(ROOT / "assets/demo/archival_atlas.jpg",quality=84,subsampling=2,optimize=True)
    total=sum(p.stat().st_size for p in movies)
    assert total < 100_000_000, f"Archive exceeds 100 MB: {total}"
    print(f"RETRO_RENTAL_ARCHIVE_OK {len(movies)} films, {total} bytes",flush=True)
if __name__=="__main__": main()
