import struct
class AX:
    def __init__(s,b):
        s.b=b; t,hs,sz=struct.unpack_from('<HHI',b,0); o=hs
        s.strings=[]; s.utf8=False; s.resmap=[]; s.nodes=[]
        while o<sz:
            ct,chs,cs=struct.unpack_from('<HHI',b,o)
            if ct==1: s._sp(o)
            elif ct==0x180: s.resmap=list(struct.unpack_from('<%dI'%((cs-8)//4),b,o+8))
            else: s.nodes.append([ct,bytearray(b[o:o+cs])])
            o+=cs
    def _sp(s,o):
        b=s.b; _,hs,sz=struct.unpack_from('<HHI',b,o); n,sn,fl,so,sso=struct.unpack_from('<IIIII',b,o+8)
        s.utf8=bool(fl&0x100); offs=struct.unpack_from('<%dI'%n,b,o+hs)
        for x in offs:
            p=o+so+x
            if s.utf8:
                l=b[p];p+=1
                if l&0x80:p+=1
                l=b[p];p+=1
                if l&0x80: l=((l&0x7f)<<8)|b[p];p+=1
                s.strings.append(b[p:p+l].decode())
            else:
                l=struct.unpack_from('<H',b,p)[0];p+=2
                s.strings.append(b[p:p+2*l].decode('utf-16le'))
    # attributes of start element node
    def attrs(s,node):
        nb=node[1]; ac=struct.unpack_from('<H',nb,16+12)[0]; out=[]
        for i in range(ac):
            out.append(list(struct.unpack_from('<IIIHBBI',nb,16+20+20*i)))
        return out
    def name(s,node):
        return s.strings[struct.unpack_from('<I',node[1],16+4)[0]]
    def set_attrs(s,node,al):
        nb=node[1]; hdr=nb[:16+20]
        struct.pack_into('<H',hdr,16+12,len(al))
        body=b''.join(struct.pack('<IIIHBBI',*a) for a in al)
        nn=bytearray(hdr)+body; struct.pack_into('<I',nn,4,len(nn)); node[1]=nn
    def add_attr_string(s,name,resid):
        # attribute-name strings must be at index < len(resmap), in resmap order: insert at end of resmap region
        i=len(s.resmap); s.strings.insert(i,name); s.resmap.append(resid)
        # shift all string refs >= i
        s._shift(i)
        return i
    def _shift(s,i):
        def fx(v): return v+1 if v!=0xffffffff and v>=i else v
        for node in s.nodes:
            ct,nb=node
            if ct in (0x100,0x101): # ns: prefix,uri
                p,u=struct.unpack_from('<II',nb,16); struct.pack_into('<II',nb,16,fx(p),fx(u))
            elif ct==0x102:
                c=struct.unpack_from('<I',nb,8+4)[0]; struct.pack_into('<I',nb,12,fx(c))
                ns,n=struct.unpack_from('<II',nb,16); struct.pack_into('<II',nb,16,fx(ns),fx(n))
                ac=struct.unpack_from('<H',nb,28)[0]
                for k in range(ac):
                    a=list(struct.unpack_from('<IIIHBBI',nb,36+20*k))
                    a[0]=fx(a[0]); a[1]=fx(a[1]); a[2]=fx(a[2])
                    if a[5]==3: a[6]=fx(a[6])
                    struct.pack_into('<IIIHBBI',nb,36+20*k,*a)
            elif ct==0x103:
                ns,n=struct.unpack_from('<II',nb,16); struct.pack_into('<II',nb,16,fx(ns),fx(n))
            elif ct==0x104:
                d=struct.unpack_from('<I',nb,16)[0]; struct.pack_into('<I',nb,16,fx(d))
    def build(s):
        # string pool utf16 (safe)
        n=len(s.strings); data=b''; offs=[]
        for x in s.strings:
            offs.append(len(data)); e=x.encode('utf-16le'); data+=struct.pack('<H',len(e)//2)+e+b'\0\0'
        while len(data)%4: data+=b'\0'
        hs=28; so=hs+4*n
        sp=struct.pack('<HHIIIIII',1,hs,so+len(data),n,0,0,so,0)+struct.pack('<%dI'%n,*offs)+data
        rm=struct.pack('<HHI',0x180,8,8+4*len(s.resmap))+struct.pack('<%dI'%len(s.resmap),*s.resmap)
        body=sp+rm+b''.join(bytes(nb) for _,nb in s.nodes)
        return struct.pack('<HHI',3,8,8+len(body))+body
