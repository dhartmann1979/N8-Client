"""Erzeugt die Referenzdaten für test/gsm610_test.dart mit libgsm (WAV49) – so wie N8 Crosslink libgsm nutzt.

Aufruf aus dem Projektordner:  python3 tool/make_gsm_fixtures.py   (braucht libgsm1)
"""
import ctypes, ctypes.util, math, os, random, struct, sys
lib = ctypes.CDLL(ctypes.util.find_library("gsm"))
lib.gsm_create.restype = ctypes.c_void_p
lib.gsm_option.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.POINTER(ctypes.c_int)]
lib.gsm_encode.argtypes=[ctypes.c_void_p,ctypes.c_void_p,ctypes.c_void_p]
lib.gsm_decode.argtypes=[ctypes.c_void_p,ctypes.c_void_p,ctypes.c_void_p]
def mk():
    h=lib.gsm_create(); one=ctypes.c_int(1); lib.gsm_option(h,4,ctypes.byref(one)); return h
OUT=os.path.join(os.path.dirname(__file__),"..","test","fixtures")
os.makedirs(OUT,exist_ok=True)
random.seed(7)
N=1600*15
pcm=[]
for i in range(N):
    t=i/8000
    seg=(i//4000)%6
    if seg==0: v=8000*math.sin(2*math.pi*300*t)+3000*math.sin(2*math.pi*1200*t)
    elif seg==1: v=random.gauss(0,4000)
    elif seg==2: v=30000*math.sin(2*math.pi*(200+800*t%1)*t)
    elif seg==3: v=0
    elif seg==4: v=32767 if (i//20)%2 else -32768
    else: v=random.gauss(0,200)*math.sin(2*math.pi*5*t)*10
    pcm.append(max(-32768,min(32767,int(v))))
raw=struct.pack("<%dh"%N,*pcm)
open(os.path.join(OUT,"in.pcm"),"wb").write(raw)
enc=mk(); out=bytearray()
src=ctypes.create_string_buffer(raw,len(raw)); base=ctypes.addressof(src)
for f in range(0,N//160,2):
    d=ctypes.create_string_buffer(65); a=ctypes.addressof(d)
    lib.gsm_encode(enc, base+f*320, a); lib.gsm_encode(enc, base+f*320+320, a+32)
    out+= d.raw
open(os.path.join(OUT,"libgsm_wav49.gsm"),"wb").write(out)
# decode
dec=mk(); pout=bytearray(); b=bytes(out); buf=ctypes.create_string_buffer(b,len(b)); bb=ctypes.addressof(buf)
for f in range(0,N//160,2):
    o=ctypes.create_string_buffer(640); oa=ctypes.addressof(o); p=bb+(f//2)*65
    lib.gsm_decode(dec, p, oa); lib.gsm_decode(dec, p+33, oa+320)
    pout+=o.raw
open(os.path.join(OUT,"libgsm_decoded.pcm"),"wb").write(pout)
print(len(out), len(pout))
