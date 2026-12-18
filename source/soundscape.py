"""Peregrine • original stereo field, synthesized from the flight and wing controls.

All signals are made here. Turbulence is a time-varying sum of correlated
pressure bands. Water, calls and reflections are located around the moving
listener. No recordings, wavetables or other sound assets are required.
"""
import math
from pathlib import Path
import re
import subprocess as sp
import numpy as np
import soundfile as sf

S = 48000
N = 37*S
C = 343.0
TAU = np.pi*2
out = Path("study")
track = np.genfromtxt(out/"track.csv",names=True,delimiter=',')
R = np.random.default_rng(47326989)
t = np.arange(N)/S
M = np.zeros((N,2))
world = np.zeros_like(M)
birdsound = np.zeros_like(M)
wings = np.zeros_like(M)

def clamp(x,a=0.,b=1.):
    return np.clip(x,a,b)

def smooth(a,b,x):
    q=clamp((x-a)/(b-a))
    return q*q*(3-2*q)

def arc(a,b,c,d,x=t):
    return smooth(a,b,x)*smooth(d,c,x)

def pulse(center,width,x=t):
    return np.exp(-((x-center)/width)**2)

def random_field(x,rate,phase=None):
    # A smoothly varying random control signal, with no periodic repetition.
    if phase is None: phase=R.uniform(0,1)
    u=(x-x[0])*rate+phase
    k=u.astype(np.int32)
    f=u-k
    g=R.normal(size=k[-1]+2)
    return g[k]+(g[k+1]-g[k])*(f*f*(3-2*f))

def gust(x,rate=2):
    return .86*random_field(x,rate)+.51*random_field(x,2.681*rate)+.27*random_field(x,7.1*rate)

def band(n,lo,hi,tilt=-1.5,sharp=4):
    # Synthesize a noise band in frequency space. Tilt in dB per octave.
    m=((n+2399)//2400)*2400
    f=np.fft.rfftfreq(m,1/S)
    f[0]=.01
    g=(f/np.sqrt(lo*hi))**(tilt/6.0206)
    g*=np.sqrt(1/((1+(lo/f)**(2*sharp))*(1+(f/hi)**(2*sharp))))
    g*=smooth(20500.,17250.,f)
    g[0]=0
    z=(R.standard_normal(len(f))+1j*R.standard_normal(len(f)))*g
    x=np.fft.irfft(z,n=m)[:n]
    return x/(np.sqrt(np.mean(x*x))+1e-16)

def at(x,points):
    return np.interp(x,*zip(*points))

def camera(x,sig):
    if isinstance(sig,str): sig=track[sig]
    return np.interp(x,track['time'],sig)

def region(a,b):
    i=slice(max(0,int(a*S)),min(N,int(b*S)))
    return i,t[i]

def pan_mono(dest,i,a,pan=0.,space=0.0):
    p=clamp(pan,-.988,.988)
    if space>0:
        k=np.arange(len(a))
        d=p*(.00027*S*space)
        dest[i,0]+=np.interp(k-d,k,a)*np.sqrt(1.-p)
        dest[i,1]+=np.interp(k+d,k,a)*np.sqrt(1.+p)
    else:
        dest[i,0]+=a*np.sqrt(1.-p)
        dest[i,1]+=a*np.sqrt(1.+p)

def stereo_band(dest,i,x,lo,hi,amplitude,corr=.45,pan=0.,tilt=-1.5,variation=.05,rate=3):
    n=len(x)
    common=math.sqrt(.5+.5*corr)*band(n,lo,hi,tilt)
    wide=math.sqrt(.5-.5*corr)*band(n,lo,hi,tilt)
    for ear,sign in enumerate((-1,1)):
        ripple=clamp(1+variation*gust(x,rate),.52,1.52)
        dest[i,ear]+=amplitude*ripple*(common+sign*wide)*np.sqrt(1.+sign*pan)

def resonant(x,f,width):
    # Quadrature modulation gives the flutter an evolving centre frequency.
    phase=np.cumsum(f,dtype=np.float64)*(TAU/S)
    return (band(len(x),1,width,0)*np.cos(phase)+
            band(len(x),1,width,0)*np.sin(phase))

def flight():
    print("Wind and pressure",flush=True)
    global M
    v=np.column_stack([np.gradient(track[k],track['time']) for k in ['px','py','pz']])
    speed=camera(t,np.linalg.norm(v,axis=1))
    roll=np.deg2rad(camera(t,'roll'))
    q=clamp((speed-27)/86)
    focus=arc(6.05,7.28,8.63,9.78)
    entering=arc(13.59,14.34,14.71,15.4)
    plunge=arc(9.83,12.41,18.91,20.69)
    turn=arc(18.26,19.55,20.22,21.57)
    pan=.231*np.sin(roll)+.104*np.tanh(gust(t,1.28))
    turbulence=1+.15*pulse(1.3,.8)+.18*pulse(5.87,.34)+.18*pulse(11.74,.33)
    turbulence+=.11*pulse(15.34,.62)+.163*pulse(19.47,.45)+.226*pulse(30.12,.69)
    flow=(.14+.835*q**1.13)*turbulence*(1-.866*focus)
    flow*=clamp(.951+.135*gust(t,1.44)+.04*gust(t,10.2),.618,1.29)
    flow*=1-.263*arc(20.33,21.3,28.61,29.68)
    i=slice(None)
    # Broad, distant hiss remains even in the lee of the folded wings.
    stereo_band(M,i,t,175,1460,.016*(1-.75*focus),.13,tilt=-4)
    stereo_band(M,i,t,2010,12230,.008*(1-.86*focus),.035,tilt=-2.8)
    body=(1+.16*turn-.24*entering)
    buffet=clamp(1+.28*gust(t,3.6)+.135*gust(t,18),.34,1.86)
    stereo_band(M,i,t,28,77,.414*body*flow*buffet,.87,.41*pan,-1.1,.15,8)
    stereo_band(M,i,t,67,183,.482*flow*(1+.08*plunge)*buffet**.62,.69,.66*pan,-2.3,.121,5)
    stereo_band(M,i,t,142,434,.351*flow*body,.41,pan,-3,.11,3.8)
    stereo_band(M,i,t,347,1125,.316*flow*(.918+.17*plunge),.28,pan,-2.8,.106,7)
    bright=(1-.55*entering)*(1-.26*focus)
    stereo_band(M,i,t,930,2890,.216*flow*bright*(.78+.23*q),.16,pan,-2.3,.12,5)
    stereo_band(M,i,t,2490,8300,.108*flow*bright*(.49+.58*q),.092,.52*pan,-3.7,.111,10)
    stereo_band(M,i,t,7800,16240,.046*flow*(.41+.63*q)*bright,.02,.67*pan,-3.6,.14,18)
    for n,rate in enumerate((82,159,315)):
        sign=(-1)**n
        pitch=rate*(.863+.74*q+.092*gust(t,2.1)+.022*gust(t,14.7))
        fluct=resonant(t,pitch,rate*.205)
        pan_mono(M,i,.084*flow*fluct*clamp(1+.41*gust(t,3.1),.08,1.74),sign*.32+pan*.32)
    # Two pockets of streaming air along the folded primaries.
    seg,x=region(9.6,21.45)
    u=arc(9.68,11.57,19.16,21.25,x)
    aq=clamp((speed[seg]-41.)/71)
    for side in (-1,1):
        tone=238+764*aq+117*aq**2+24*gust(x,2.3)+18*gust(x,11.71)+39*side
        amp=u*(.49+.51*aq)*(.94+.23*gust(x,3.38))
        amp*=1-.73*entering[seg]
        whistle=.096*resonant(x,tone,36)+.041*resonant(x,1.94*tone,81)
        whistle+=.022*resonant(x,2.76*tone,126)
        pan_mono(M,seg,amp*whistle,side*.604+.12*pan[seg])
    # Pressure and a light veil of moisture at the two cloud edges.
    for center,size,slope in [(11.5,.29,.42),(14.07,.37,-.26),(15.09,.32,.38)]:
        seg,x=region(center-1,center+1)
        env=pulse(center,size,x)
        stereo_band(M,seg,x,1640,11500,.092*env,.21,slope,-3.2,.14,19)
        stereo_band(M,seg,x,46,146,.19*env,.78,slope*.48,-1.5,.11,10)

def sweep(dest,center,span,weight,pan,down=True):
    seg,x=region(center-3*span,center+4*span)
    u=(x-center)/span
    skirt=pulse(0,1.08,u)+.31*pulse(.82,1.4,u)
    snap=pulse(-.04,.47,u)
    pitch=56+98*smooth(1.22,-1.35,u)
    pitch*=1+.063*random_field(x,29)
    low=.43*resonant(x,pitch,38)+.74*band(len(x),38,178,-1.43)
    mid=.7*band(len(x),152,602,-2.21)+.18*band(len(x),523,1660,-2.62)
    body=(low*skirt+mid*(.48*skirt+.61*snap))
    pan_mono(dest,seg,weight*body*(1+.12*gust(x,24)),pan,.76)
    stereo_band(dest,seg,x,642,2720,.27*weight*skirt,.23,pan,-3.7,.26,26)
    stereo_band(dest,seg,x,2088,10910,.203*weight*snap,.14,pan,-3.6,.25,30)
    # Flexible vanes brush past in a slightly uneven train of transients.
    for s in (-1,1):
        for k in range(7 if down else 4):
            c=center+span*(.13*k-.47+R.normal(0,.082))
            a=span*R.uniform(.08,.25)
            h,y=region(c-a*3,c+a*3)
            mode=R.uniform(940,3320)
            grain=band(len(y),mode,mode*2.96,-3.2)
            grain+=1.2*band(len(y),.34*mode,mode*.79,-2.6)
            e=pulse(c,a,y)
            pan_mono(dest,h,grain*e*weight*R.uniform(.042,.123),s*R.uniform(.24,.79))

def wingbeats():
    print("Feathers and articulation",flush=True)
    # Positive flap is an upraised wing. The loudest stroke follows its
    # zero crossing on the way down. Each side rustles independently.
    for side,key in [(-1,'wing_L'),(1,'wing_R')]:
        q=camera(t,key)
        flutter=clamp(1+.36*gust(t,4.32)+.17*gust(t,23),.061,2.1)
        air=(.008+.033*q)*flutter*(1-.81*camera(t,'tuck'))
        sl=slice(None)
        pan_mono(wings,sl,air*band(N,222,1880,-3.9),side*.76)
        pan_mono(wings,sl,.51*air*band(N,1675,9510,-2.96),side*.82)
    beat=track['flap']
    for i in np.nonzero(beat[:-1]*beat[1:]<0)[0]:
        phase=beat[i]/(beat[i]-beat[i+1])
        center=(i+phase-3)/60
        down=beat[i]>0
        power=np.max(np.abs(beat[i-7:i+7]))
        if power<.075: continue
        scale=.272 if down else .118
        if center<6: scale*=.77
        if 18<center<21: scale*=1.13
        width=R.uniform(.068,.088) if down else R.uniform(.048,.062)
        sweep(wings,center+.012,width,scale*power,R.uniform(-.16,.16),down)
    # Turn of the head, extension, tuck, and the two take-up loads.
    for args in [(5.79,.17,.082,-.14),(6.76,.141,.058,.32),
                 (9.64,.178,.124,.16),(10.135,.102,.534,-.076),
                 (10.246,.045,.158,.35),(19.32,.217,.295,.065),
                 (19.596,.103,.322,-.142),(19.83,.15,.194,.096),
                 (23.41,.173,.115,-.26),(26.35,.161,.088,.37),
                 (28.862,.152,.246,-.12),(29.237,.246,.188,.12),
                 (33.55,.28,.069,-.35)]:
        sweep(wings,*args)
    # Muted internal pulse as the gaze narrows on the moving flock.
    for j,center in enumerate([6.948,7.301,7.622,7.924,8.225,8.511,8.795,9.084]):
        i,x=region(center-.09,center+.23)
        phase=x-center
        loud=arc(6.83,7.25,8.69,9.17,x)
        pressure=pulse(-.004,.025,phase)+.57*pulse(.072,.033,phase)
        beat=band(len(x),46,87,-1.5)*.42+resonant(x,58+9*np.tanh(-phase*32),14)*.66
        pan_mono(wings,i,loud*pressure*beat*.128,.012)

def channel(z):
    left=smooth(-50,-385,z)
    return (30*(1-math.cos(max(z,0)*.0112))+6.5*math.sin(.015*z)
            -56*smooth(225,475,z)+100*smooth(660,1180,z)-55*left+28*smooth(-90,-190,z))

def relative(point,x):
    # Signed head-relative azimuth and distance, interpolated in camera time.
    dx=point[0]-track['px']; dy=point[1]-track['py']; dz=point[2]-track['pz']
    d=np.sqrt(dx*dx+dy*dy+dz*dz)
    side=(dx*track['rx']+dy*track['ry']+dz*track['rz'])/d
    front=(dx*track['fx']+dy*track['fy']+dz*track['fz'])/d
    return camera(x,d),camera(x,side),camera(x,front)

def surf(point,radius,gain,span=1.1,fall=False):
    d,_,_=relative(point,track['time'])
    c=track['time'][d.argmin()]
    i,x=region(c-span,c+span)
    d,side,front=relative(point,x)
    # The retarded time of each sound source produces a Doppler shift and
    # correctly shortens the approach relative to the sound behind the bird.
    src=x-d/C
    src=S*(src-src[0])
    n=int(np.ceil(src.max()))+3
    y=np.arange(n)/S
    def hear(signal):
        return np.interp(src,np.arange(n),signal)
    width=radius*1.27 if fall else radius
    amp=gain*arc(-1,-.61,.61,1,(x-c)/span)/np.sqrt(1+(d/width)**2)
    amp*=1+.051*gust(x,11.6)
    if fall:
        bass=.64*band(n,32,159,-1.9)+.68*band(n,126,603,-1.2)
        air=.55*band(n,420,2170,-2.4)+.4*band(n,1650,7980,-2.2)
        air+=.21*band(n,6150,13700,-3.1)
    else:
        bass=.51*band(n,80,301,-1.6)+.55*band(n,250,1000,-1.5)
        air=.52*band(n,750,4310,-2.27)+.34*band(n,3470,12300,-3)
        air+=.09*band(n,10450,14700,-3.2)
    low=hear(bass*(1+.153*gust(y,3.5)))
    spray=hear(air*clamp(1+.231*gust(y,7.7)+.11*gust(y,21),.13,2.28))
    hi=amp*clamp(.82+.264*front,.4,1.)*np.exp(-d/147.)
    pan_mono(world,i,amp*low,side*(.49 if fall else .641),.74)
    pan_mono(world,i,hi*spray,side*(.676 if fall else .91),.96)
    if fall:
        stereo_band(world,i,x,107,1450,.52*amp,.18,side*.41,-2.5,.12,6)
        stereo_band(world,i,x,786,12790,.59*hi,.02,side*.3,-2.39,.12,6)
        stereo_band(world,i,x,28,124,.42*amp,.65,side*.36,-2.25,.16,3)

def spray(dest,center,span,count,weight,pan=0.,mist=False):
    # Independent droplets. Short, filtered splats with a ringing cavity.
    begin=center-2*span;end=center+2*span
    i,x=region(begin,end)
    aux=np.zeros((len(x),2))
    for j in range(count):
        sec=R.normal(center,.54*span)
        pos=round((sec-begin)*S)
        size=R.random()
        f0=R.uniform(1280,4750)*(1.5 if mist else 1.)
        decay=R.uniform(.00066,.0028)*(.7 if mist else 1.2)
        dur=int(decay*7*S)
        if pos+dur>len(x) or pos<0: continue
        y=np.arange(dur)/S
        direction=clamp(pan+R.uniform(-.88,.88),-.98,.98)
        impulse=np.exp(-y/decay)*smooth(0,.00019,y)
        tonal=np.sin(y*TAU*f0*(1+.078*y/decay))*impulse
        hiss=R.standard_normal(dur)*impulse
        s=(.5*tonal+.68*hiss)*size*size*weight
        aux[pos:pos+dur,0]+=s*np.sqrt(1-direction)
        aux[pos:pos+dur,1]+=s*np.sqrt(1+direction)
    dest[i]+=aux

def river():
    print("River, passes and spray",flush=True)
    i,x=region(16.1,33.8)
    h=camera(x,'py')
    falloff=(1./(1+(h/11.)**1.24))**.75
    wet=arc(16.2,20.49,29.38,33.55,x)*falloff
    white=arc(20.18,21.27,28.75,29.98,x)
    bubbles=clamp(1+.24*gust(x,3.63),.57,1.52)
    stereo_band(world,i,x,65,367,.167*wet,.37,tilt=-2.6)
    stereo_band(world,i,x,290,1352,.153*wet*bubbles,.19,tilt=-3.34)
    stereo_band(world,i,x,1076,8590,.151*wet*white*bubbles,.04,tilt=-2.8,variation=.15)
    stereo_band(world,i,x,7200,15690,.053*wet*white*bubbles,.04,tilt=-4.1,variation=.12)
    # Source positions on the gravel bars and at the plunge pool.
    for z,dx,scale in [(-90,-3.2,1.12),(-18,19,.84),(18,-11,1.04),(73,14,.84),
                       (106,12.8,.78),(131,-8.9,1.05),(175,7.2,1.17),(193,-8.7,1.16),
                       (229,14,.76),(248,11,.81),(263,-4,.95),(285,6.7,1.12),
                       (299,-2.9,.76),(336,10,1.17),(382,-7.4,.73),(403,10,.98),
                       (436,-9,.78),(475,10,.7),(498,-8,1.06),(524,6.8,1.11),(571,7.7,.89)]:
        surf((channel(z)+dx,.365,z),6.75,.193*scale)
    for z in [-85,92,182,277,296,391,490,555]:
        surf((channel(z),.11,z),5.53,.197,span=.883)
    surf((-41.57,1.6,469.8),13.8,.506,span=4.25,fall=True)
    surf((-44.86,19.4,471),15.2,.195,span=3.95,fall=True)
    # Deflected air from the nearest outcrops. Follow the side of each pass.
    for center,p,span,scale in [(20.72,-.58,.12,.111),(21.174,-.82,.081,.177),
            (21.741,.734,.096,.113),(22.199,-.887,.068,.337),(22.801,.87,.075,.211),
            (22.97,-.71,.096,.162),(23.82,-.83,.092,.177),(24.154,.9,.069,.228),
            (24.795,.846,.093,.177),(25.824,.8,.064,.239),(26.56,-.818,.148,.142),
            (27.54,-.761,.082,.181),(27.97,.76,.103,.182),
            (28.49,.18,.23,.124),(29.62,-.41,.48,.122),(31.56,.67,.47,.088)]:
        i,x=region(center-5*span,center+5*span)
        u=(x-center)/span
        spread=1/(1+u*u)
        amp=scale*spread*arc(-5,-3,3,5,u)
        freq=(164.-82*np.tanh(u))*(1+.094*gust(x,15.6))
        air=.667*resonant(x,freq,40)+.65*band(len(x),66,371)
        air+=.374*band(len(x),314,1450)+.092*band(len(x),1680,8380)
        pan_mono(world,i,air*amp,p*(.61+.39*spread),.99)
    spray(world,14.36,.84,1830,.082,mist=True)
    spray(world,20.94,.49,360,.112)
    spray(world,22.21,.258,676,.124,-.23)
    spray(world,23.84,.48,874,.104)
    spray(world,24.37,.228,211,.126,-.19)
    spray(world,25.82,.31,500,.119,.34)
    spray(world,27.038,.278,2754,.139,-.28)
    spray(world,28.49,.44,1097,.134)
    i,x=region(26.44,27.72)
    spray_hit=pulse(27.018,.142,x)+.321*pulse(27.137,.285,x)
    stereo_band(world,i,x,1850,14630,.179*spray_hit,.23,-.52,-2.1,.29,48)
    stereo_band(world,i,x,148,1230,.274*spray_hit,.49,-.43,-3.3,.195,21)

def cry(start,length,shape,volume,side,coarse=.4,local=False):
    # A two-source syrinx. Slight detuning, frequency jitter, a breathy
    # onset and irregular amplitude modulation produce a rough call.
    i,x=region(start,start+length)
    y=x-start
    u=y/length
    base=at(u,shape)
    if local:
        pos=[track[n] for n in ('bx','by','bz')]
        dist,direction,front=relative(pos,x)
        direction*=.869
        base=base*clamp(1-np.gradient(dist)*S/C,.61,1.39)
        volume=volume*(.38+.62/np.sqrt(1+(dist/10.)**2))*(.81+.19*front)
    else:
        direction=side+.047*np.sin(5*u)
    breath=band(len(x),2500,9120,-3.2)
    shiver=1+.013*random_field(x,39)+.011*random_field(x,109)
    pitch=base*shiver*(1+.015*np.sin(38*y+R.random()*TAU))
    ph=TAU*np.cumsum(pitch)/S
    ph2=TAU*np.cumsum(pitch*(1.034+.029*random_field(x,22)))/S
    rough=.51+.39*np.sin(ph*.486)+.124*random_field(x,89)
    tone=.7*np.sin(ph)+.85*np.sin(2*ph)+.43*np.sin(3*ph)+.17*np.sin(4*ph)
    tone+=coarse*(.48*np.sin(ph2)+.65*np.sin(2*ph2)+.39*np.sin(3*ph2))
    tone*=(.923+.15*random_field(x,53))*(1.+coarse*(rough-.5))
    amp=arc(0,.103,.51,1,u)*(.71+.37*pulse(.3,.39,u))
    s=(tone+.39*coarse*breath)*amp*volume
    pan_mono(birdsound,i,s,direction,.92)

def calls():
    print("Distant calls and the flock",flush=True)
    long_call=[(0,885),(.09,1180),(.146,1340),(.22,1293),(.34,1332),(.48,1236),(.7,1083),(.77,1009),(1,732)]
    gull=[(0,525),(.083,801),(.19,851),(.23,897),(.37,836),(.46,857),(.70,682),(.75,706),(1,613)]
    short=[(0,735),(.13,916),(.27,895),(.69,736),(1,537)]
    cry(1.37,.79,long_call,.022,-.39,.22)
    cry(2.27,.214,short,.009,-.42,.35)
    cry(7.403,.576,gull,.012,.147,.33)
    cry(8.056,.29,short,.0088,.314,.46)
    cry(20.727,.423,short,.060,.365,.49)
    cry(21.11,.397,gull,.104,.508,.61)
    cry(21.276,.55,gull,.227,-.29,.62,True)
    cry(21.705,.264,short,.043,-.653,.54)
    # Soft, distant return over the lake.
    cry(34.47,.90,[(0,810),(.13,1128),(.21,1197),(.405,1137),(.443,1160),(.68,1037),(.92,757),(1,822)],.018,.324,.27)
    cry(35.602,.323,short,.008,.286,.28)
    sweep(birdsound,21.548,.057,.188,-.715)
    sweep(birdsound,21.348,.089,.071,.62)

def eddies():
    print("Foam and transient water",flush=True)
    # Short, inharmonic resonances of entrained air in turbulent water.
    # Transients are spatially independent. Groups come from the same eddy.
    for center,width,panning,amp in [
            (20.51,.35,-.18,.63),(21.205,.143,-.66,.58),(21.87,.19,.51,.56),
            (22.218,.137,-.39,.94),(22.89,.214,.42,.78),(23.91,.22,-.17,.94),
            (24.29,.34,.33,.83),(24.849,.156,.76,.56),(25.72,.27,.67,.93),
            (26.456,.15,-.66,.54),(27.036,.38,-.51,1.21),(27.68,.217,-.52,.81),
            (28.061,.23,.57,.75),(28.52,.26,-.25,1.08),(29.25,.28,-.33,.58)]:
        i,x=region(center-2*width,center+2*width)
        foam=np.zeros((len(x),2))
        n=int(3150*width)
        for group in range(n//32):
            mean=R.normal(center,width*.55)
            size=R.uniform(.5,1.85)
            side=clamp(panning+.33*R.normal(),-.96,.96)
            strength=R.uniform(.52,1.43)
            for j in range(32):
                start=round(S*(R.normal(mean,.021)-x[0]))
                f=clamp(np.exp(R.uniform(5.27,8.11))*size,145,5912)
                tau=(.0066*(600/f)**.57)*R.uniform(.48,1.79)
                samples=round(S*4.6*tau)
                if start<0 or start+samples>len(x): continue
                y=np.arange(samples)/S
                # A newly pinched-off bubble rapidly changes its radius.
                phase=(f*TAU)*(y+.32*tau*np.log1p(y/tau))
                env=smooth(0,.13*tau,y)*np.exp(-y/tau)
                ring=np.sin(phase)+.28*np.sin(1.678*phase)+.33*R.standard_normal(len(phase))
                a=env*ring*R.uniform(.16,.93)*strength
                sl=slice(start,start+samples)
                foam[sl,0]+=math.sqrt(1-side)*a
                foam[sl,1]+=math.sqrt(1+side)*a
        world[i]+=foam*.13*amp
    for center,w,p,weight in [(11.53,.34,.52,.061),(14.26,.54,-.36,.086),
                (15.06,.25,.17,.079),(21.14,.109,-.62,.091),(22.205,.071,-.67,.19),
                (23.89,.131,-.54,.162),(25.81,.114,.72,.147),(27.012,.124,-.63,.31),
                (27.114,.074,-.26,.161),(27.601,.094,-.65,.152),(28.541,.128,-.42,.166)]:
        i,x=region(center-w*3,center+w*5)
        time=(x-center)/w
        power=(.85*pulse(-.12,.69,time)+.47*pulse(.42,1.29,time))
        env=clamp(1+.26*gust(x,33.2)+.19*gust(x,109),.13,2.3)
        whoosh=band(len(x),1170,4270,-1.69)*.784+band(len(x),3910,14350,-3.1)*.514
        whoosh+=.64*band(len(x),96,790,-2.4)
        pan_mono(world,i,whoosh*power*weight*env,p,.71)
    # Scattered mountain echoes are separate from the much shorter gorge tail.
    for when,wide,amp in [(10.153,.12,.113),(19.331,.206,.094),(28.979,.221,.048)]:
        i,x=region(when-.45,when+.48)
        for side in (-1,1):
            y=(x-when)/wide
            e=pulse(0,.85,y)*(.65+.336*np.cos(47*y+side)+.19*np.sin(91*y))
            scratch=band(len(x),768,4190,-3.7)+.74*band(len(x),3915,10200,-1.71)
            pan_mono(wings,i,amp*e*scratch,side*.73)

def echo(source,amount,taps,decay,spacing):
    # Diffuse reflections use a short binaural impulse response. The high
    # frequencies decay more quickly than the rumble between the walls.
    n=int(decay*S)
    k=np.arange(n)/S
    result=np.zeros_like(M)
    for ear in range(2):
        data=source[:,ear]*.59+source[:,1-ear]*.41
        for lag,amp in taps:
            offset=round(S*(lag+R.uniform(-spacing,spacing)))
            result[offset:,ear]+=data[:-offset]*amp
        wet=band(n,68,2160,-.42)*np.exp(-k*6.4/decay)
        wet+=band(n,1090,8270,-2.93)*np.exp(-k*14./decay)*.66
        wet*=smooth(.014,.062,k)
        wet*=.33/np.sqrt(wet@wet)
        size=1 << (N+n).bit_length()
        signal=np.fft.rfft(data,n=size)
        response=np.fft.rfft(wet,n=size)
        result[:,ear]+=np.fft.irfft(signal*response,n=size)[:N]
    return amount*result

def field():
    print("Early reflections and late field",flush=True)
    canyon=arc(22.36,24.04,30.66,32.85)
    source=(world*.88+wings*1.24+.154*M+birdsound*.82)*canyon[:,None]
    gorge=echo(source,.64,[(.058,.19),(.093,.158),(.164,.117),(.222,.099),(.318,.076)],1.87,.0058)
    far=echo(birdsound+.36*wings+.035*world,.72,[(.161,.124),(.328,.107),(.589,.092)],2.72,.027)
    return gorge+far

def level(audio):
    # Use the EBU R128 meter for gain measurement only.
    p=sp.run(['ffmpeg','-hide_banner','-nostats','-f','f32le','-ar',str(S),'-ac','2','-i','-',
        '-af','ebur128=peak=true:framelog=verbose','-f','null','-'],
        input=np.asarray(audio,dtype='<f4').tobytes(),stderr=sp.PIPE,check=True)
    stats=p.stderr.decode(errors='ignore').split('Summary:')[-1]
    return tuple(float(re.search(k+r':\s+([.\d-]+)',stats)[1]) for k in ('I','LRA','Peak'))

def limit(data):
    # Stereo-linked gain below .8 (about -2 dBFS) with a 6ms lookahead.
    block=48
    maxima=abs(data).reshape(-1,block*2).max(axis=1)
    envelope=np.maximum(1,maxima/.789)
    for i in range(1,len(envelope)):
        envelope[i]=max(envelope[i],1+.985*(envelope[i-1]-1))
    for i in range(len(envelope)-2,-1,-1):
        envelope[i]=max(envelope[i],envelope[i+1]-.058)
    envelope=np.maximum(np.roll(envelope,-1),np.maximum(np.roll(envelope,1),envelope))
    # 1 ms blocks with a raised-cosine smoothing kernel
    kernel=np.hanning(9)
    envelope=1+np.convolve(envelope-1,kernel/kernel.sum(),'same')
    envelope=np.maximum(envelope,np.maximum(1,maxima/.792))
    envelope=np.maximum(np.roll(envelope,-1),np.maximum(np.roll(envelope,1),envelope))
    gain=np.interp(np.arange(N)/block,np.arange(len(maxima)),1/envelope)
    return data*gain[:,None],gain

def decibels(x):return 20*np.log10(np.maximum(1e-10,x))
def rms(x):return np.sqrt(np.mean(x*x))

def master(audio):
    print("Mastering",flush=True)
    f=np.fft.rfftfreq(N,1/S)
    eq=at(f,[(0,0.),(16,0.),(25,.64),(41,.91),(82,1.),(175,1.),(346,1.),
             (970,1.),(1740,1.),(3600,.97),(7300,.96),(12900,.94),(15120,.87),(19300,0.),(24000,0.)])
    audio*=arc(0,.232,36.364,36.998)[:,None]
    for ear in range(2):
        audio[:,ear]=np.fft.irfft(eq*np.fft.rfft(audio[:,ear]))
    target=-17.5
    raw=level(audio*.0625)
    value=.0625*10**((target-raw[0])/20)
    done,gain=limit(audio*value)
    print("Mix LUFS, range, peak",level(done),"peak gain reduction %.2f dB"%(-decibels(gain.min())))
    assert np.isfinite(done).all() and np.max(abs(done))<.85
    print("Second   Peak   RMS     Mid/side correlation")
    for j in range(37):
        u=done[j*S:(j+1)*S]
        print(f'{j:6d} {decibels(abs(u).max()):6.2f} {decibels(rms(u)):6.2f}    {np.corrcoef(u.T)[0,1]:.3f}')
    sf.write(out/'soundtrack.wav',done,S,subtype='PCM_24')
    print(f'{len(done)} sample frames at {S} Hz')

if __name__=='__main__':
    flight()
    wingbeats()
    river()
    calls()
    eddies()
    reflections=field()
    master(M+world+wings+birdsound+reflections)
