import numpy as np
def den(x,floor_db=9,over=1.2,sm=0.6):
    n,hop=512,256;bins=257
    win=np.sqrt(0.5-0.5*np.cos(2*np.pi*np.arange(n)/n))
    pad=n;p=np.concatenate([np.zeros(pad),x,np.zeros(pad+hop)])
    frames=(len(p)-n)//hop+1;out=np.zeros(len(p))
    fg=10**(-floor_db/20);cur=np.full(bins,np.inf);subs=[np.full(bins,np.inf)]*4;si=0;ins=0
    sp=None;pg=np.ones(bins)
    for f in range(frames):
        s=f*hop;X=np.fft.rfft(p[s:s+n]*win);P=np.abs(X)**2
        sp=P.copy() if sp is None else .85*sp+.15*P
        cur=np.minimum(cur,sp);noise=np.minimum(cur,np.min(subs,axis=0))*1.8
        g=np.where(P>1e-12,1-over*noise/np.maximum(P,1e-12),1)
        g=np.clip(g,fg,1);g=sm*pg+(1-sm)*g;pg=g
        ins+=1
        if ins>=47: subs[si]=cur;si=(si+1)%4;cur=np.full(bins,np.inf);ins=0
        out[s:s+n]+=np.fft.irfft(X*g,n)*win
    return out[pad:pad+len(x)]
rng=np.random.default_rng(0);sr=16000;t=np.arange(sr*20)/sr
env=(np.sin(2*np.pi*0.4*t)>0)*1.0
sig=0.1*env*sum(np.sin(2*np.pi*f*t*(1+0.02*np.sin(2*np.pi*3*t)))/k for k,f in enumerate([150,300,450,600,900,1500],1))
nz=0.02*rng.standard_normal(len(t))
y=den(sig+nz)
# identity check
print("identity err",np.abs(den(sig,floor_db=0.0001,over=0)-sig).max())
def snr(a,ref):return 10*np.log10(np.sum(ref**2)/np.sum((a-ref)**2))
print("SNR in %.2f out %.2f"%(snr(sig+nz,sig),snr(y,sig)))
q=slice(sr*5,None);m=env[q]==0
print("noise-only rms in/out",np.sqrt(np.mean(nz[q][m]**2)),np.sqrt(np.mean(y[q][m]**2)))
