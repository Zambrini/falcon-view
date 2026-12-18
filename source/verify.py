"""Verify the delivery and compare each frame to the lossless RGB render."""
import argparse
import hashlib
import json
import re
import os
import subprocess as sp
from fractions import Fraction
from pathlib import Path

import numpy as np

os.chdir(Path(__file__).resolve().parent.parent)
study=Path('study')
cache=study/'rgb'
ff=['ffmpeg','-nostdin','-hide_banner','-v','error','-xerror','-threads','4']

def sha256(path):
    h=hashlib.sha256()
    with open(path,'rb') as f:
        for b in iter(lambda:f.read(1024**2),b''):
            h.update(b)
    return h.hexdigest()

def inspect(p,n):
    data=json.loads(sp.check_output(['ffprobe','-v','error','-show_entries',
       'stream=index,codec_type,codec_name,width,height,pix_fmt,sample_aspect_ratio,display_aspect_ratio,duration,start_time,avg_frame_rate,time_base,nb_frames,channels,sample_rate,color_space,color_transfer,color_primaries,bit_rate:packet=pts,dts,duration,stream_index:format=size,duration',
       '-of','json',str(p)]))
    v=next(s for s in data['streams'] if s['codec_type']=='video')
    videos=[k for k in data.pop('packets') if k['stream_index']==v['index']]
    assert (v['width'],v['height'],Fraction(v['avg_frame_rate']))==(1920,1080,60)
    assert v['sample_aspect_ratio']=='1:1' and v['display_aspect_ratio']=='16:9'
    assert len(videos)==int(v['nb_frames'])==n
    unit=Fraction(v['time_base'])
    pts=sorted(k['pts'] for k in videos)
    dts=[k['dts'] for k in videos]
    assert all(pts[i]*unit==Fraction(i,60) for i in range(n)), 'Nonuniform presentation timeline'
    assert all((dts[i]-dts[i-1])*unit==Fraction(1,60) for i in range(1,n)), 'Nonuniform decode timeline'
    assert all(k['duration']*unit==Fraction(1,60) for k in videos)
    assert float(v['start_time'])==0 and float(v['duration'])==n/60
    assert v['codec_name']=='h264' and v['pix_fmt']=='yuv420p'
    assert v['color_space']==v['color_transfer']==v['color_primaries']=='bt709'
    if n==2220:
        a=next(s for s in data['streams'] if s['codec_type']=='audio')
        assert a['codec_name']=='aac' and a['channels']==2 and a['sample_rate']=='48000'
        assert float(a['start_time'])==0 and abs(float(a['duration'])-37.)<.001
        assert float(data['format']['duration'])==37.
    data['timing']='All timestamps verified at uniform 1/60 s intervals'
    data['sha256']=sha256(p)
    return data

def acoustics(p):
    cmd=['ffmpeg','-hide_banner','-nostats','-xerror','-i',str(p),'-vn','-af',
         'ebur128=peak=true:framelog=verbose','-f','null','-']
    output=sp.run(cmd,stderr=sp.PIPE,check=True).stderr.decode()
    report=output.split('Summary:')[-1]
    loud,spread,peak=(float(re.search(k+r':\s+([-\d.]+)',report)[1]) for k in ('I','LRA','Peak'))
    assert -21<loud<-14 and peak<-.8
    sound=sp.check_output([*ff,'-i',str(p),'-vn','-f','f32le','-'])
    samples=np.frombuffer(sound,dtype='<f4').reshape(-1,2)[:37*48000]
    assert len(samples)==37*48000 and np.isfinite(samples).all() and abs(samples).max()<1
    rms=np.mean(samples.reshape(370,-1,2)**2,axis=1)**.5
    assert np.min(rms[2:-4])>1e-4
    result=dict(integrated_LUFS=loud,range_LU=spread,peak_dBTP=peak)
    original=study/'soundtrack.wav'
    if original.is_file():
        source=sp.check_output([*ff,'-i',str(original),'-f','f32le','-'])
        ref=np.frombuffer(source,dtype='<f4').reshape(-1,2)
        assert samples.shape==ref.shape
        result['waveform_correlation']=[np.corrcoef(ref[:,i],samples[:,i])[0,1] for i in range(2)]
        assert min(result['waveform_correlation'])>.99
    return result

def compare(p,frames,source=None):
    prefix='comparison' if frames==2220 else 'test-comparison'
    ssim=study/(prefix+'-ssim.log')
    psnr=study/(prefix+'-psnr.log')
    inputs=['-f','concat','-safe','0','-i',str(cache/'all.ffconcat')] if source is None else ['-i',source]
    scale='scale=in_range=full:out_color_matrix=bt709:out_range=limited:flags=lanczos+accurate_rnd+full_chroma_int'
    graph=(f'[0:v]{scale},format=yuv420p,setpts=PTS-STARTPTS,split=2[a][b];'
           '[1:v]setpts=PTS-STARTPTS,split=2[c][d];'
           f'[c][a]ssim=stats_file={ssim}[s];[d][b]psnr=stats_file={psnr}[p]')
    sp.run([*ff,*inputs,'-threads','4','-i',str(p),'-filter_complex_threads','4',
            '-filter_complex',graph,'-map','[s]','-map','[p]','-an','-f','null','-'],check=True)
    quality={}
    for name,path,field in [('ssim',ssim,'All'),('psnr_dB',psnr,'psnr_avg')]:
        vals=np.array([float(re.search(field+r':([^ ]+)',line)[1]) for line in path.read_text().splitlines()])
        assert len(vals)==frames
        quality[name]={'mean':float(vals.mean()),'min':float(vals.min()),
                     'worst_frame':int(vals.argmin()),'p01':float(np.quantile(vals,.01))}
    return quality

def flight_path():
    path=np.genfromtxt(study/'clearance.csv',delimiter=',',names=True)
    assert len(path)==37*240+1
    fly=np.genfromtxt(study/'track.csv',delimiter=',',names=True)
    xyz=np.column_stack([fly[k] for k in ['px','py','pz']])
    speed=np.linalg.norm(np.gradient(xyz,fly['time'],axis=0),axis=1)
    result={'checks':len(path),'camera_peak_speed_m_s':round(speed.max(),2),
            'starting_height_m':round(fly[3]['py'],3),'nearest_bird_m':round(fly['prey_dist'].min(),3)}
    for field in ['nearest','water','water_envelope']:
        i=path[field].argmin()
        assert path[i][field]>.5
        result[field]={'metres':path[i][field],'time':path[i]['time']}
    return result

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('path',nargs='?',type=Path,default=Path('film/Peregrine.mp4'))
    ap.add_argument('--no-reference',action='store_true')
    ap.add_argument('--test-second',type=int,help='Compare a single test encode against one completed clip')
    args=ap.parse_args()
    is_test=args.test_second is not None
    n=60 if is_test else 2220
    data=inspect(args.path,n)
    if not is_test: data['audio']=acoustics(args.path)
    if (study/'clearance.csv').exists() and (study/'track.csv').exists():
        data['path']=flight_path()
    print(json.dumps(data,indent=2),flush=True)
    if not args.no_reference:
        src=str(cache/f'{args.test_second:02d}.mov') if is_test else None
        data['transcode']=compare(args.path,n,src)
        print(json.dumps(data['transcode'],indent=2))
        assert data['transcode']['ssim']['mean']>.96
    if not is_test:
        (study/'verification.json').write_text(json.dumps(data,indent=2)+'\n')
    print('Verified',args.path)

if __name__=='__main__':
    main()
