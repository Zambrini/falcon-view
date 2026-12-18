#!/usr/bin/env python3
"""Build Peregrine. Frames are rendered once into per-second, lossless RGB clips."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess as sp
import sys
import time
from fractions import Fraction
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)
SRC = Path('source')
STUDY = Path('study')
CACHE = STUDY / 'rgb'
OUT = Path('film')
FPS = 60
SECONDS = 37
WIDTH, HEIGHT = 1920, 1080
OPTIONS = ['-w', str(WIDTH), '-fps', str(FPS), '-mesh', '.90', '-shutter', '.36']
FF = ['ffmpeg', '-nostdin', '-hide_banner', '-v', 'error', '-xerror', '-y']
TRACK = STUDY / 'track.csv'
SOUND = STUDY / 'soundtrack.wav'
PICTURE = STUDY / 'picture.mp4'
FILM = OUT / 'Peregrine.mp4'

def info(*values):
    when = datetime.now(timezone.utc).strftime('%m-%d %H:%M:%S UTC')
    print(when, *values, flush=True)

def count(second):
    # Extra samples resolve the glints on the moving water and the shafts of
    # light at the exit. These are rays per native pixel, never larger frames.
    for end, spp in ((6,112),(10,128),(15,112),(19,128),(24,176),(26,144),
                     (28,128),(30,176),(33,128),(37,176)):
        if second < end:
            return spp
    raise ValueError(second)

def digest(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as f:
        for b in iter(lambda:f.read(2**20), b''):
            h.update(b)
    return h.hexdigest()

def version():
    inputs = [SRC/'renderer.mm', Path('Makefile'), *sorted(SRC.glob('*.hpp')), *sorted(SRC.glob('*.metal'))]
    h = hashlib.sha256()
    for p in inputs:
        h.update(p.name.encode('ascii'))
        h.update(p.read_bytes())
    h.update(repr(OPTIONS).encode('ascii'))
    return h.hexdigest()

def stream(path):
    raw=sp.check_output(['ffprobe','-v','error','-select_streams','v:0',
                         '-show_streams','-of','json',str(path)])
    return json.loads(raw)['streams'][0]

def inspect(path, frames):
    v = stream(path)
    assert (v['width'],v['height']) == (WIDTH,HEIGHT)
    assert Fraction(v['avg_frame_rate']) == Fraction(FPS)
    assert int(v['nb_frames']) == frames
    assert abs(float(v['duration'])-frames/FPS) < .0001
    assert abs(float(v['start_time'])) < .0001
    return v

def cached(clip, scene, sec):
    record=clip.with_suffix('.json')
    if clip.exists() and record.exists():
        r=json.loads(record.read_text())
        if (r['scene']==scene and r['second']==sec and r['spp']==count(sec)
            and clip.stat().st_size==r['bytes'] and digest(clip)==r['sha256']):
            inspect(clip,FPS)
            return True
    return False

def draw(sec, scene):
    start=time.monotonic()
    clip=CACHE/f'{sec:02d}.mov'
    spp=count(sec)
    if cached(clip,scene,sec):
        info('Verified cached clip',clip)
        return clip
    info('Drawing second',sec,'at',spp,'samples per pixel')
    incoming=clip.with_suffix('.part.mov')
    render=['./falcon',*OPTIONS,'-s',str(spp),'-frames',str(sec*FPS),str((sec+1)*FPS),'-pipe']
    encode=[*FF,'-f','rawvideo','-pixel_format','rgba','-video_size',f'{WIDTH}x{HEIGHT}',
            '-framerate',str(FPS),'-i','pipe:0','-an','-c:v','libx264rgb','-pix_fmt','rgb24',
            '-crf','0','-g','30','-preset','veryfast','-threads','4','-video_track_timescale','60000',
            '-f','mov',str(incoming)]
    log=clip.with_suffix('.log')
    with log.open('wb') as f:
        with sp.Popen(render,stdout=sp.PIPE,stderr=f) as engine:
            try:
                sp.run(encode,stdin=engine.stdout,check=True)
            finally:
                engine.stdout.close()
            if engine.wait():
                raise RuntimeError(f'Render failed. See {log}')
    v=inspect(incoming,FPS)
    assert v['pix_fmt']=='gbrp'
    frames=[int(l.split()[1]) for l in log.read_text().splitlines() if l.startswith('frame ')]
    assert frames == list(range(sec*FPS,(sec+1)*FPS))
    if version()!=scene:
        raise RuntimeError('Renderer sources changed during the shot')
    incoming.replace(clip)
    row={'scene':scene,'second':sec,'spp':spp,'bytes':clip.stat().st_size,
         'sha256':digest(clip),'elapsed':round(time.monotonic()-start,2),'command':render}
    clip.with_suffix('.json').write_text(json.dumps(row,indent=2)+'\n')
    info('Completed',clip,f"{row['elapsed']:.1f} s",f"{row['bytes']/1e6:.1f} MB")
    return clip

def picture(clips):
    assert len(clips)==SECONDS
    lst=CACHE/'all.ffconcat'
    lst.write_text('ffconcat version 1.0\n'+''.join(f"file '{p.name}'\nduration 1.0\n" for p in clips))
    info('Encoding the continuous 1080p60 picture')
    tmp=PICTURE.with_suffix('.part.mp4')
    sp.run([*FF,'-f','concat','-safe','0','-i',str(lst),'-an',
        '-vf','scale=in_range=full:out_color_matrix=bt709:out_range=limited:flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p,setsar=1,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709',
        '-c:v','libx264','-preset','slow','-crf','13.5','-profile:v','high','-level:v','4.2',
        '-maxrate','57M','-bufsize','61M','-g','120','-pix_fmt','yuv420p','-threads','8',
        '-x264-params','colorprim=bt709:transfer=bt709:colormatrix=bt709','-color_range','tv','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709',
        '-video_track_timescale','60000','-movflags','+faststart',str(tmp)],check=True)
    inspect(tmp,FPS*SECONDS)
    tmp.replace(PICTURE)
    info('Encoded',PICTURE,digest(PICTURE))

def sound():
    sp.run(['make','flightcheck'],check=True)
    with TRACK.open('wb') as f:
        sp.run(['./flightcheck'],stdout=f,check=True)
    sp.run([sys.executable,str(SRC/'soundscape.py')],check=True)
    info('Synthesized',SOUND)

def mux():
    inspect(PICTURE,SECONDS*FPS)
    tmp=STUDY/'finished.mp4'
    sp.run([*FF,'-i',str(PICTURE),'-i',str(SOUND),
        '-map','0:v:0','-map','1:a:0','-c:v','copy','-c:a','aac','-b:a','320k','-ar','48000',
        '-metadata','title=Peregrine','-metadata','comment=An original procedural flight through the mountains.',
        '-metadata:s:v:0','handler_name=Flight','-metadata:s:a:0','handler_name=Wind and water',
        '-movflags','+faststart',str(tmp)],check=True)
    inspect(tmp,FPS*SECONDS)
    sp.run([*FF,'-i',str(tmp),'-f','null','-'],check=True)
    sp.run([sys.executable,str(SRC/'check.py'),str(tmp),'--final','--name','final'],check=True)
    tmp.replace(FILM)
    info('Verified',FILM,digest(FILM))

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('task',choices=['draw','picture','encode','sound','mux','all'],nargs='?',default='all')
    ap.add_argument('--start',type=int,default=0)
    ap.add_argument('--end',type=int,default=SECONDS)
    args=ap.parse_args()
    for p in (STUDY,CACHE,OUT):
        p.mkdir(exist_ok=True)
    clips=[]
    if args.task in ('all','picture','draw'):
        sp.run(['make','falcon'],check=True)
        scene=version()
        info('Scene',scene)
        if args.task!='draw' and (args.start,args.end)!=(0,SECONDS):
            ap.error('Partial ranges are available for draw only')
        if not (0<=args.start<args.end<=SECONDS):
            ap.error('Second range must be inside 0–37')
        for sec in range(args.start,args.end):
            if version()!=scene:
                raise RuntimeError('Sources changed during production')
            clips.append(draw(sec,scene))
    if args.task=='encode':
        scene=version()
        for sec in range(SECONDS):
            clip=CACHE/f'{sec:02d}.mov'
            if not cached(clip,scene,sec):
                raise RuntimeError(f'Missing {clip}. Run the picture task.')
            clips.append(clip)
    if args.task in ('all','picture','encode'):
        picture(clips)
    if args.task in ('all','sound'):
        sound()
    if args.task in ('all','mux'):
        mux()

if __name__=='__main__':
    main()
