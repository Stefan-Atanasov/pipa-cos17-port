import sys
def ihex(b):
    out=[]
    def rec(addr,typ,data):
        r=bytes([len(data),(addr>>8)&255,addr&255,typ])+data
        out.append(':'+r.hex().upper()+'%02X'%((-sum(r))&255))
    for off in range(0,len(b),16):
        if off and off%0x10000==0:
            rec(0,2,((off>>4)&0xffff).to_bytes(2,'big'))
        rec(off&0xffff,0,b[off:off+16])
    out.append(':00000001FF')
    return '\n'.join(out)+'\n'
mode=sys.argv[1]
if mode=='check':
    b=open(sys.argv[2],'rb').read(); print(ihex(b)==open(sys.argv[3]).read())
else:
    d=open(sys.argv[2],'rb').read(); s=int(sys.argv[3]); b=d[s:s+245760]
    o=len(b)-4096; assert (b[o]+b[o+1])&255==255 and b[-3:]==b'NVT', 'bad blob'
    open(sys.argv[4],'w').write(ihex(b)); print('written ver',b[o])
