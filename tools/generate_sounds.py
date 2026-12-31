import numpy as np
from scipy.signal import butter,sosfilt,fftconvolve
from scipy.io import wavfile
from pathlib import Path
sr=32000
import argparse

parser = argparse.ArgumentParser(description="Build the AirRideFX WAV library from synthetic waveforms.")
parser.add_argument("output",type=Path,help="Directory for the generated files")
out=parser.parse_args().output
out.mkdir(parents=True,exist_ok=True)
durations=[250,500,750,1000,1250,1500,1750,2000,2250,2500,2750,3000,3250,3500,3750,4000,4500,5000,5500,6000,7000,8000,9000,10000]
rng=np.random.default_rng(33042)
pi=np.pi
def norm(x):return x/(np.std(x)+1e-12)
def filt(x,lo,hi,n=2):
 return sosfilt(butter(n,[lo,hi],btype='bandpass',fs=sr,output='sos'),x)
def ramp(t,width):
 return 0.5-0.5*np.cos(pi*np.clip(t/width,0,1))
def noise(t,l,h):return norm(filt(rng.normal(size=t.size),l,h))
def flutter(t,hz):
 return np.interp(t,np.arange(int(t[-1]*hz)+3)/hz,rng.normal(size=int(t[-1]*hz)+3))
def phase(freq):return 2*pi*np.cumsum(freq)/sr
def click(t,start,weight=1):
 u=t-start; p=np.maximum(u,0)
 return weight*ramp(u,.0005)*(np.exp(-p/.003)*noise(t,1150,7300)+
    np.exp(-p/.009)*(.8*np.sin(2*pi*1350*p)+1.33*np.sin(2*pi*543*p)+.7*np.sin(2*pi*2430*p))+
    1.4*np.exp(-p/.016)*np.sin(2*pi*167*p))
def body(x):
 # short early reflections off undertray, ground, bumper and chassis
 y=x.copy()
 for ms,k in [(1.38,.21),(3.7,-.16),(8.84,.14),(11.5,.087),(17.16,.078),(26.5,.043)]:
  d=int(sr*ms*.001)
  y[d:]+=k*x[:-d]
 tau=np.arange(int(.17*sr))/sr
 ir=norm(filt(rng.normal(size=len(tau)),350,3600))*np.exp(-tau/.028)
 y+=fftconvolve(x,ir*0.0055)[:len(x)]
 return filt(y,66,12300)
def valve(seconds,up):
 t=np.arange(round(sr*seconds))/sr
 x=np.zeros_like(t)
 # Offset the two valve pairs slightly. The start has more pressure and a brighter spectrum.
 for i in (0,1):
  start=.009+i*min(.052,seconds*.07)
  end=seconds-min(.117,seconds*.22)-i*min(.039,seconds*.05)
  u=t-start; z=np.clip(u/(end-start),0,1)
  crack=ramp(u,.003)*np.exp(-np.maximum(u,0)/.045)
  gate=ramp(u,min(.029,seconds*.065))*ramp(end-t,min(seconds*.17,.24))
  jitter=.036*flutter(t,41)+.018*flutter(t,143)+.061*flutter(t,7)
  if up:
   # An enclosed feed line, audible for longer as the pressure equalizes.
   env=gate*(.90-.49*z**1.5+jitter+.14*np.sin(pi*z)+.075*np.sin(13*z))
   buzz=phase((625+93*i+220*z+9*flutter(t,19)))
   flow=.38*noise(t,225,855)+.43*noise(t,530,1490)+.32*noise(t,1490,3100)
   flow+=.23*noise(t,3000,6100)*(1-.6*z)+.061*np.sin(buzz)+.048*np.sin(2.03*buzz)
   flow+=.27*noise(t,825+i*105,973+i*105)+.1*np.sin(buzz*1.49)+.14*noise(t,130,265)
   x+=env*flow+.22*crack*noise(t,2450,6600)
  else:
   # Two exhaust ports: dense initial jet, hollow resonance, softer low tail.
   env=gate*(.78*np.exp(-1.78*z)+.20*(1-z**4)+jitter*.62)
   bright=.57*noise(t,3480,8880)+.235*noise(t,6100,11500)+.24*noise(t,3700+i*400,5200+i*400)
   low=.29*noise(t,300,1370)+.43*noise(t,1340,3590)+.16*noise(t,1650,1990)
   x+=env*(bright*(1-.63*z)+low)+.38*crack*noise(t,2600,10400)
   x+=.10*gate*(1-z)*noise(t,142,410)
  x+=click(t,start-.004,.36 if i==0 else .19)+click(t,end-.045,.24 if up else .14)
 return body(x)*(.060 if up else .090)
def compressor():
 # Two separate, slightly detuned reciprocating 12 V motor/pump assemblies, trunk filtered.
 t=np.arange(round(sr*6.4))/sr
 x=np.zeros_like(t)
 for i,(start,stop,rev) in enumerate([(.046,5.86,54.3),(.278,5.89,55.9)]):
  u=t-start;v=np.maximum(u,0); off=np.maximum(t-stop,0)
  run=ramp(u,.035)*np.exp(-off/.062)
  speed=rev*(1-.76*np.exp(-v/.040)+.045*np.exp(-v/.65)-.035*v/6+.003*flutter(t,10)+.0017*flutter(t,38))*np.exp(-off/.19)
  p=phase(speed)
  motor=sum(a*np.sin(k*p+ph) for k,a,ph in [(1,.16,0),(2,.42,.2),(3,.19,.8),(4,.14,.4),(5,.08,1),(6,.073,.8),(8,.053,2),(12,.058,2),(18,.026,1.3)])
  pulse=(.5+.5*np.cos(p+.3))**12
  intake=(.5+.5*np.cos(p-2.4))**5
  motor+=.36*norm(filt(pulse,190,640))+.28*norm(filt(pulse,570,1330))+.16*norm(filt(intake,90,320))
  motor+=noise(t,500,2300)*(.12+.67*pulse)+noise(t,560,845)*.105
  motor+=noise(t,168,485)*(.22+.24*intake)+.12*noise(t,2000,4450)*intake
  motor+=.15*np.sin(phase(speed*16+.55*flutter(t,30)))*(.8+.35*np.sin(p))
  x+=run*motor*(.94+.047*flutter(t,6)+.08*np.sin(2*p))
  x+=click(t,start-.025,.83)+click(t,stop,.67)
 x+=.60*ramp(t-5.916,.008)*np.exp(-np.maximum(t-5.916,0)/.057)*noise(t,950,5050)
 return body(x)*.035
def save(name,x):
 x=.79*np.tanh(x/.79)
 x*=ramp(np.arange(len(x))[::-1]/sr,.019)
 assert np.max(abs(x))<.85 and np.all(np.isfinite(x))
 for prefix,gain in [('',1),('soft_',.50)]:
  wavfile.write(out/(prefix+name+'.wav'),sr,np.round(32767*x*gain).astype('<i2'))
 if name in ['up_2500','down_2500','compressor']:
  print(name, 'dBFS RMS/peak',20*np.log10([np.std(x),np.max(abs(x))]))
for ms in durations:
 for k in ['up','down']:
  save(k+'_'+str(ms),valve(ms/1000,k=='up'))
save('compressor',compressor())

# Match the 0.3.2 gain change after quantization, then join rise and pump
# into one WAV. VISE replaces a playing clip on a second playback call.
for prefix in ('','soft_'):
 path=out/(prefix+'compressor.wav')
 _,pump=wavfile.read(path)
 pump=pump.astype(np.int32)*2
 assert np.max(np.abs(pump))<32768
 pump=pump.astype('<i2')
 wavfile.write(path,sr,pump)
 for ms in durations:
  _,rise=wavfile.read(out/(prefix+'up_'+str(ms)+'.wav'))
  combined=np.concatenate([rise,np.zeros(round(sr*.45),dtype='<i2'),pump])
  wavfile.write(out/(prefix+'fill_'+str(ms)+'.wav'),sr,combined)


# Resume the original compressor at 200 ms intervals with a 6 ms fade-in.
import wave, struct
audio = out
def write(name,data):
 with wave.open(str(audio/(name+'.wav')),'wb') as f:
  f.setparams((1,2,32000,0,'NONE','not compressed'))
  f.writeframes(data)
write('silence',bytes(32*64))
for pre in ('','soft_'):
 with wave.open(str(audio/(pre+'compressor.wav')),'rb') as f: pcm=f.readframes(f.getnframes())
 for ms in range(200,6400,200):
  data=bytearray(pcm[ms*64:])
  for i in range(192):
   struct.pack_into('<h',data,2*i,round(struct.unpack_from('<h',data,2*i)[0]*i/192))
  write(f'{pre}pump_{ms}',data)
# One solenoid per trim request. Short muffled fill and brighter open exhaust.
# Use a separate stream so this never changes any of the preset sounds.
rng=np.random.default_rng(43885)
for up in (True,False):
 for take in range(1,4):
  t=np.arange(round(sr*(.119 if up else .137)))/sr
  v=1+.045*(take-2)
  close=(.057 if up else .066)*v
  u=np.maximum(0,t-.004)
  flow=ramp(t-.004,.0028 if up else .0015)*ramp(close-t,.012)
  flow*=np.exp(-u/(.055 if up else .039))*(1+.06*flutter(t,140))
  if up:
   gas=.79*noise(t,530,2290)+.39*noise(t,2100,5080)+.16*noise(t,245,590)
   gas+=.13*np.sin(phase(v*(865+410*(1-np.exp(-u/.026)))))
  else:
   gas=.92*noise(t,2700,9350)+.53*noise(t,1250,4040)+.17*noise(t,540,1020)
   gas+=.14*np.sin(phase(v*(1750+1050*np.exp(-u/.018))))
  x=gas*flow+click(t,.001,.27 if up else .22)+click(t,close,.19 if up else .14)
  x=body(x)*(.095 if up else .115)
  save(('trimup_' if up else 'trimdown_')+str(take),x)
