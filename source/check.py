"""Decode the entire film and measure continuity. Save frame samples for human review."""
import argparse, csv, json, subprocess
from fractions import Fraction
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
ap=argparse.ArgumentParser()
ap.add_argument('path')
ap.add_argument('--final',action='store_true')
ap.add_argument('--name',default='monitor')
ap.add_argument('--times',default='')
args=ap.parse_args()
probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',args.path]))
videos=[s for s in probe['streams'] if s['codec_type']=='video']
assert len(videos)==1
v=videos[0]
rate=Fraction(v['avg_frame_rate'])
print(v['codec_name'],v['width'],v['height'],rate,float(v['duration']),v['nb_frames'])
assert v['width']*9==v['height']*16 and v['width']<=1920 and v['height']<=1080
if args.final:
    assert (v['width'],v['height'],rate,v['pix_fmt'])==(1920,1080,60,'yuv420p')
    assert int(v['nb_frames'])==2220
    a=next(s for s in probe['streams'] if s['codec_type']=='audio')
    assert a['codec_name']=='aac' and int(a['sample_rate'])==48000 and int(a['channels'])==2
    print('audio',a['codec_name'],a['channels'],a['sample_rate'],a['duration'])
    assert abs(float(a['duration'])-37)<.03
name=args.name
width=384
height=width*9//16
length=width*height*3
p=subprocess.Popen(['ffmpeg','-v','error','-xerror','-i',args.path,'-vf',f'scale={width}:{height}:flags=bicubic','-an','-pix_fmt','rgb24','-f','rawvideo','-'],stdout=subprocess.PIPE)
times=[float(x) for x in args.times.split(',')] if args.times else [float(x) for x in np.arange(0,37,.5)]+[36.98]
at={min(int(v['nb_frames'])-1,round(t*rate)) for t in times}
shots=[]
metrics=[]
i=0
while True:
    raw=p.stdout.read(length)
    if not raw:break
    assert len(raw)==length
    a=np.frombuffer(raw,dtype=np.uint8).reshape(height,width,3)
    if i in at: shots.append((i,Image.fromarray(a)))
    y=(a[:,:,0].astype(np.float32)*.2126+a[:,:,1]*.7152+a[:,:,2]*.0722).astype(np.float32)
    diff=abs(y-prev) if i else np.zeros_like(y)
    metrics.append([i,i/float(rate),y.mean(),y.std(),diff.mean(),diff.max(),np.mean(diff[height//3:height*2//3,width//3:width*2//3])])
    prev=y
    i+=1
assert p.wait()==0
assert i==int(v['nb_frames'])
assert abs(i/float(rate)-37)<.03
m=np.array(metrics)
print('Decoded',i,'frames, mean brightness range',m[:,2].min(),m[:,2].max(),'max difference',m[:,4].max())
for s in range(37):
    y=m[(m[:,1]>=s)&(m[:,1]<s+1)]
    print('t=%2d   L %5.1f   detail %5.2f   diff %5.1f ... %5.1f  centre %5.1f'%(s,y[:,2].mean(),y[:,3].mean(),y[:,4].mean(),y[:,4].max(),y[:,6].mean()))
assert m[:,2].min()>5 and m[:,2].max()<252
assert m[1:,4].min()>.01
with open('study/'+name+'-quality.csv','w') as out:
    writer=csv.writer(out)
    writer.writerow(['frame','time','luma','sigma','delta','max_delta','centre_delta'])
    writer.writerows(metrics)
for j in range(0,len(shots),16):
    section=shots[j:j+16]
    sheet=Image.new('RGB',(4*width,((len(section)+3)//4)*(height+17)))
    draw=ImageDraw.Draw(sheet)
    for c,(frame,img) in enumerate(section):
        x=c%4*width;y=c//4*(height+17)
        sheet.paste(img,(x,y))
        draw.text((x+4,y+height+1),'%05.2f s  •  %04d'%(frame/float(rate),frame),fill='white')
    sheet.save(f'study/{name}{j//16:02d}.jpg',quality=94)
