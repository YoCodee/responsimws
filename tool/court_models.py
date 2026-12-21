"""Build Y-up GLB court dioramas in metres. Python 3.10+, no dependencies."""
import json
import random
import struct
from math import cos, sin, pi, sqrt
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'assets/models'
WHITE, INK, GOLD, RED = 'fff9e4', '192739', 'f4b62a', 'f45320'
STEEL, CONCRETE = '697881', 'aaa99f'
vertices = bytearray()
points = []


def sub(a, b):
    return tuple(x-y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    u, v, w = b
    return y*w-z*v, z*u-x*w, x*v-y*u


def unit(a):
    length = sqrt(sum(x*x for x in a))
    return tuple(x/length for x in a)


def face(color, a, b, c, d=None):
    normal = unit(cross(sub(b, a), sub(c, a)))
    rgb = [round((v/255)**2.2*65535) for v in bytes.fromhex(color)]
    for p in ((a, b, c, a, c, d) if d else (a, b, c)):
        points.append(p)
        vertices.extend(struct.pack('<6f4H', *p, *normal, *rgb, 65535))


def box(color, x, y, z, w, h, depth):
    for i in range(3):
        for s in (-1, 1):
            corners = []
            for u, v in [(-1,-1), (1,-1), (1,1), (-1,1)]:
                signs = [s, u, s*v]
                corners.append(tuple(p + size*signs[j-i]/2 for j, (p, size)
                                     in enumerate(zip((x,y,z), (w,h,depth)))))
            face(color, *corners)


def rod(color, a, b, radius, sides=6):
    axis = unit(sub(b, a))
    u = unit(cross(axis, (0,1,0) if abs(axis[1]) < .9 else (1,0,0)))
    v = cross(axis, u)
    def offset(p, t):
        return tuple(x + radius*(cos(t)*y + sin(t)*z) for x,y,z in zip(p,u,v))
    for i in range(sides):
        t, r = i*2*pi/sides, (i+1)*2*pi/sides
        face(color, offset(a,t), offset(a,r), offset(b,r), offset(b,t))


def circle(x, y, radius, width=.08, side=0, color=WHITE):
    def at(t, r):
        return x + r*cos(t), y, r*sin(t)
    start = pi/2 if side == 1 else -pi/2
    for i in range(48 if side else 96):
        a, b = start+i*pi/48, start+(i+1)*pi/48
        face(color, at(a,radius-width/2), at(b,radius-width/2),
             at(b,radius+width/2), at(a,radius+width/2))


def hoop(s, outdoor):
    post = GOLD if outdoor else 'f5f1e9'
    box(post, s*15.25, 1.72, 0, .28, 3.44, .28)
    box(post, s*14, 3.4, 0, 2.5, .18, .18)
    if not outdoor:
        box('b62338', s*15.25, .72, 0, 1.18, 1.44, 1.2)
        box(RED, s*14.65, .72, 0, .06, 1.42, 1.18)
    for z in (-.69, .69):
        rod(post, (s*15.25,2.2,0), (s*12.84,3.67,z), .067)
    if outdoor:
        box(GOLD,s*12.8,3.43,0,.09,1.08,1.84)
    else:
        rod(WHITE,(s*15.25,1.25,0),(s*12.84,3.35,0),.115)
    for w, h, y in [(1.8,1.05,3.43),(.61,.46,3.28)]:
        for sign in (-1,1):
            box(WHITE if outdoor else 'b42738',12.74*s,y,sign*w/2,.03,h,.045)
            box(WHITE if outdoor else 'b42738',12.74*s,y+sign*h/2,0,.03,.045,w)
    box(RED,12.68*s,3.05,0,.2,.06,.14)
    def rim(i, level=0):
        t = (i + level*.5)*pi/6
        r = .234 - .023*level
        return s*12.36+r*cos(t), 3.05-.135*level, r*sin(t)
    for i in range(12):
        rod(RED,rim(i),rim(i+1),.024)
        for j in range(3):
            for k in (i,i-1):
                rod(WHITE,rim(i,j),rim(k,j+1),.006,3)


def court(outdoor):
    paint = 'e9a244' if outdoor else '244a76'
    box('555861',0,-.42,0,33,.62,19)
    box('dda449' if outdoor else INK,0,-.065,0,32.8,.09,18.8)
    if outdoor:
        box('995984',0,-.02,0,28,.04,15)
    else:
        for i in range(50):
            left = -14
            while left < 14:
                length = min(random.uniform(2,5),14-left)
                box(random.choice(['d79958','e9b777','e0a765','eaba83','dca267']),
                    left+length/2,-.01,-7.35+i*.3,length-.003,.02,.298)
                left += length
    for s in (-1,1):
        if outdoor:
            box(paint,11.1*s,.009,0,5.8,.014,4.9)
        box(WHITE,14*s,.03,0,.09,.016,15.08)
        box(WHITE,0,.03,7.5*s,28,.016,.09)
        box(WHITE,8.2*s,.03,0,.085,.016,4.9)
        for z in (-1,1):
            box(WHITE,11.1*s,.03,z*2.45,5.8,.016,.08)
            box(WHITE,13.18*s,.03,z*6.75,1.64,.016,.08)
            for x in (9.5,10.35,11.2,12.05):
                box(WHITE,x*s,.03,z*2.55,.08,.016,.19)
        circle(8.2*s,.044,1.8)
        circle(12.36*s,.045,6.75,side=s)
        circle(12.36*s,.044,1.25,side=s)
        hoop(s,outdoor)
    if outdoor:
        circle(0,.02,.89,1.76,color=paint)
    circle(0,.04,1.8)
    box(WHITE,0,.05,0,.08,.01,15)


def tree(x,z,h):
    rod('715038',(x,-.2,z),(x,h*.8,z),.16)
    for dx,dz,scale in [(0,0,1),(.72,.35,.68),(-.7,-.3,.74)]:
        rings = []
        for j,(r,y) in enumerate([(.34,-1),(1,-.48),(.84,.5),(.28,1.18)]):
            ring = []
            for i in range(8):
                a = i*pi/4+j*.21
                radius = r*scale*random.uniform(1.12,1.58)
                ring.append((x+dx+radius*cos(a),h*scale+y*scale,z+dz+radius*sin(a)))
            rings.append(ring)
        for j in range(3):
            for i in range(8):
                a,b = rings[j][i-1],rings[j][i]
                c,d = rings[j+1][i],rings[j+1][i-1]
                color = random.choice([['265746','335c32'],['47753f','326948'],['80a64b','659146']][j])
                face(color,a,d,c)
                face(color,a,c,b)
        for i in range(8):
            face('83a853',rings[-1][i],rings[-1][i-1],(x+dx,h*scale+1.26*scale,z+dz))


def exterior():
    box('597c4e',0,-.65,0,37,.54,23)
    box('bcb6a5',0,-.29,0,35,.3,21)
    for i in range(13):
        tree(-15.6+i*2.6,-10.7,random.uniform(2.8,5.2))
    for i in range(6):
        tree(17.2,-8+i*3.1,random.uniform(2.9,4.4))
    for s in (-1,1):
        for y,h in [(.16,.4),(.38,.07),(1.48,.038),(2.87,.055)]:
            color = 'c89432' if y==.16 else '48595a'
            box(color,0,y,s*9.25,32.5,h,.12)
            for z in (-5,5):
                box(color,s*16.2,y,z,.12,h,8.5)
        for i in range(-6,7):
            box(STEEL,i*2.7,1.45,s*9.25,.088,2.9,.088)
        for z in [-7,-5,-3,-.75,.75,3,5,7]:
            box(STEEL,s*16.2,1.45,z,.08,2.9,.08)
        for i in range(-60,61):
            box('596968',i*.266,1.6,s*9.25,.012,2.5,.012)
        for i in range(1,10):
            box('596968',0,.36+i*.25,s*9.25,32.4,.012,.012)
        for x in (-10,10):
            box(STEEL,x,3.15,9.8,.13,6.3,.13)
            box(INK,x,6.27,9.65,1.12,.54,.22)
            box(WHITE,x,6.27,9.53,1,.44,.04)
    for i in range(3):
        box(CONCRETE,-16.6-i*.38,-.12-i*.09,0,.4,.21,1.7)


def lettering(text, y, size):
    # Five-by-seven lettering on the street-facing wall, viewed from -Z.
    glyphs = {
        'A':[14,17,17,31,17,17,17], 'B':[30,17,17,30,17,17,30],
        'D':[30,17,17,17,17,17,30], 'G':[15,16,16,23,17,17,15],
        'I':[31,4,4,4,4,4,31], 'K':[17,18,20,24,20,18,17],
        'L':[16,16,16,16,16,16,31], 'M':[17,27,21,21,17,17,17],
        'N':[17,25,25,21,19,19,17], 'O':[14,17,17,17,17,17,14],
        'P':[30,17,17,30,16,16,16], 'R':[30,17,17,30,20,18,17],
        'U':[17,17,17,17,17,17,14], ' ':[0]*7,
    }
    for i, char in enumerate(text):
        for row, bits in enumerate(glyphs[char]):
            for col in range(5):
                if bits & (16 >> col):
                    x = (3*len(text)-1-i*6-col)*size
                    box(GOLD,x,y+(3-row)*size,-13.33,size*1.01,size*1.01,.06)


def arena():
    wall, trim, glass = 'eeeae1', 'ba2333', '25323c'
    box(CONCRETE,0,-.48,-1.4,39,.58,29.8)
    box(wall,0,4,-13,38,8.35,.32)
    box('434853',0,2.62,-13.2,15,5.45,.13)
    lettering('GOR BINAMUDA',4.53,.155)
    lettering('PANGKALPINANG',3.29,.139)
    for y,width in [(5.44,15.4),(2.48,10.2)]:
        box(trim,0,y,-13.3,width,.14,.13)
    for x in range(-15,16,5):
        box(trim,x,6.77,-13.2,.14,2.65,.13)
        for dx in (-1.28,0,1.28):
            box(glass,x+dx,6.62,-13.19,1.2,.83,.08)
            box(glass,x+dx,6.62,-12.79,1.2,.83,.08)
    for s in (-1,1):
        box(trim,5*s,1.2,-13.3,.14,2.6,.13)
        for x in (7.55,13.1,18.7):
            box(trim,x*s,3.95,-13.26,.24,8,.15)
        box(wall,s*11,3.56,-14.25,6.7,.4,2.5)
        box(trim,s*11,3.8,-14.25,6.8,.1,2.58)
        for x in (8.45,13.55):
            box(STEEL,x*s,1.64,-15.18,.26,3.52,.26)
        for x in (9.6,10.9,12.2,16.5):
            box(glass,x*s,1.34,-13.21,1.17,2.58,.12)
            for i in range(5):
                box(STEEL,x*s,.58+i*.37,-13.29,1.16,.04,.06)
        box(wall,18.9*s,4,0,.24,8.35,26)
        x = 18.9*s
        face(wall,(x,8,-13),(x,12,0),(x,8,13))
        for z in (-10,10):
            box(glass,18.73*s,1.3,z,.16,2.7,2)
        # End terraces and suspended electronic scoreboards.
        for row in range(5):
            box('edbf21' if s==1 else trim,s*(16.12+.54*row),.23*row,0,.55,.46*row+.34,14)
        box(INK,18.68*s,5.92,0,.16,2.12,4.55)
        for z in (-1.55,-.7,.7,1.55):
            for y in (5.48,6.36):
                box(GOLD,18.54*s,y,z,.1,.1,.55)
            for dz in (-.26,.26):
                box(GOLD,18.54*s,5.92,z+dz,.1,.9,.095)
        for y in (5.75,6.08):
            box('ef4930',18.54*s,y,0,.1,.13,.13)
        for y in (1,1.45):
            rod(STEEL,(s*15.84,y,-7),(s*15.84,y,7),.045)
        for z in range(-7,8,2):
            box(STEEL,15.84*s,.7,z,.075,1.5,.075)
        box(trim,s*15.84,.39,0,.11,.86,14)
    # Exposed section through the pitched roof keeps the floor visible.
    def roof(x,z):
        return (x,12.1+z*.29,z)
    for i in range(10):
        z = -14+i*.48
        face('c1c8cb' if i%2 else 'd5d7d5',roof(-20,z),roof(-20,z+.48),
             roof(20,z+.48),roof(20,z))
    for x in range(-20,21):
        rod(STEEL,roof(x,-14),roof(x,-9.2),.042)
    for x in range(-18,19,6):
        rod('40494e',(x,8,-13),(x,11.95,0),.12)
        rod(STEEL,(x,8,-13),(x,9.8,-9.5),.075)
        for z in (-9,-4):
            box(WHITE,x,11.63+z*.30,z,1.15,.13,.52)
    for z in (-9,-4,0):
        rod(STEEL,(-19,11.95+z*.30,z),(19,11.95+z*.30,z),.078)
    for row in range(6):
        for i,color in enumerate(['225196','227450','225196','227450']):
            box(color,(i-1.5)*8,.21*row,-9.06-row*.61,7.5,.42*row+.4,.64)
    for x in range(-16,17,4):
        box(wall,x,2.74,-12.32,.28,5.7,.3)
    box(wall,0,5.33,-11.15,37.6,.45,3.3)
    box(wall,0,.42,-8.53,34,.98,.15)
    for y in (1.1,1.52):
        rod(STEEL,(-17,y,-8.52),(17,y,-8.52),.045)
    for x in range(-17,18,2):
        box(STEEL,x,1.18,-8.52,.06,.74,.06)
    for x in range(-15,16,3):
        box(trim if x%2 else '383679',x,.43,-8.43,2.92,.78,.05)
    for s in (-1,1):
        box(trim,0,.08,s*8.55,30,.08,.3)
        box(trim,8*s,.28,9.45,11,.65,.3)
        for x in range(3,14,2):
            box(STEEL,x*s,.96,9.45,.06,.8,.06)
        rod(STEEL,(2.5*s,1.34,9.45),(13.5*s,1.34,9.45),.05)


def save(kind):
    # A single draw call per court. Colours are linear, normalized RGBA16.
    coords = list(zip(*points))
    size = len(vertices)
    gltf = dict(asset={'version':'2.0'},scene=0,scenes=[dict(nodes=[0])],
        nodes=[dict(mesh=0,name='BinaMuda '+kind)],
        buffers=[dict(byteLength=size)],
        bufferViews=[dict(buffer=0,byteLength=size,byteStride=32,target=34962)],
        accessors=[dict(bufferView=0,byteOffset=offset,componentType=component,
                        count=len(points),type=shape,**extra)
                   for offset,component,shape,extra in [
                       (0,5126,'VEC3',dict(min=list(map(min,coords)),max=list(map(max,coords)))),
                       (12,5126,'VEC3',{}),(24,5123,'VEC4',dict(normalized=True))]],
        meshes=[dict(primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,COLOR_0=2),material=0)])],
        materials=[dict(doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.82))])
    data = json.dumps(gltf,separators=(',',':')).encode()
    data += b' '*(-len(data)%4)
    header = struct.pack('<4sIII4s',b'glTF',2,28+len(data)+size,len(data),b'JSON')
    (OUT/(kind+'.glb')).write_bytes(header+data+struct.pack('<I4s',size,b'BIN\0')+vertices)
    print(kind, len(points)//3, 'triangles', size, 'bytes of geometry')


if __name__ == '__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    for kind, environment in [('indoor', arena), ('outdoor', exterior)]:
        vertices.clear()
        points.clear()
        random.seed(19)
        court(kind=='outdoor')
        environment()
        save(kind)
