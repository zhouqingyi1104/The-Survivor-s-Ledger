"""Fit period tunics to the same four Quaternius skeletons used by character.gd.

The bone palette is kept in original Godot skin order. Sleeves join the shoulder
at the armhole and end inside the original wrists. No faces are deleted
from the player's licensed source models.
"""
import json
from pathlib import Path
import numpy as np
from PIL import Image
from folk_mesh import Writer,Surface,read_glb,unpack

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'assets/models/folk'
WHITE=np.ones(3)

def gray(value):
    return WHITE*value

def ease(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2*t)

def upright(s,rows,color,sides=36,warp=None):
    s.rings([([x,y,z],[rx,0,0],[0,0,rz]) for x,y,z,rx,rz in rows],color,sides,warp)

def panel(s,a,b,w,color,offset=.0):
    # Draw a strip of binding on the cloth. The two edges follow the same front depth.
    edges=[]
    for i,(p,q) in enumerate(zip(a,b)):
        v=[]
        for j,pt in enumerate((p,q)):
            v.append(s.vertex(np.array(pt)+[0,0,offset],[j*w,i*.22],color))
        if edges:
            s.face(edges[0],edges[1],v[1],[0,0,1]); s.face(edges[0],v[1],v[0],[0,0,1])
        edges=v


def open_armholes(shell, rows, sides):
    """Keep the original chest, back and neckline; expose a rim on each side."""
    low = next(i for i, row in enumerate(rows) if row[0] == 1.30)
    high = next(i for i, row in enumerate(rows) if row[0] == 1.528)
    half = sides // 8
    cuts, rims = set(), {}
    for sign, center in [(1, 0), (-1, sides // 2)]:
        for row in range(low, high):
            for offset in range(-half, half):
                cuts.add(row * sides + (center + offset) % sides)
        rim = []
        for row in range(low, high + 1):
            for offset in range(-half, half + 1):
                if row in (low, high) or abs(offset) == half:
                    rim.append(row * (sides + 1) + (center + offset) % sides)
        rims[sign] = rim
    shell.faces = [face for i, face in enumerate(shell.faces) if i // 2 not in cuts]
    return rims


def set_sleeve(shell, rim, sleeve_start, sides, sign):
    """Sew the two cut pieces through the same vertices, including during arm lifts."""
    def angle(i):
        _, y, z = shell.pts[i]
        return np.arctan2(z + .047, y - 1.417)

    rim = sorted(rim, key=angle)
    # Begin at the top of the sleeve, then travel towards the chest.
    top = min(range(len(rim)), key=lambda j: abs(angle(rim[j])))
    rim = rim[top:] + rim[:top]
    angles = np.unwrap([angle(i) for i in rim])
    angles = np.append(angles - angles[0], 2*np.pi)
    sleeve = list(range(sleeve_start, sleeve_start + sides + 1))
    rim = rim + rim[:1]
    # Carry the sleeve's grain around the armhole. The chest keeps its own
    # cut direction on UV duplicates at the exact same skin positions.
    wrap = shell.uv[sleeve[-1]][0] - shell.uv[sleeve[0]][0]
    start_v = shell.uv[sleeve[0]][1]
    seam = []
    for a, source in zip(angles, rim):
        distance = abs(shell.pts[sleeve[0]][0] - shell.pts[source][0])
        seam.append(shell.vertex(shell.pts[source],
                    [wrap*a/(2*np.pi), start_v-distance*shell.uv_per_metre], shell.tint[source]))
    # One bias-cut course between chest and upper arm spreads both the shading
    # and the skin bend; a single long triangle would crease across the shoulder.
    course = []
    for j, outer in enumerate(sleeve):
        a = 2*np.pi*j/sides
        i = min(len(seam)-2, np.searchsorted(angles, a, side="right") - 1)
        t = (a - angles[i]) / (angles[i+1] - angles[i])
        left, right = seam[i:i+2]
        inside = (1-t)*shell.pts[left] + t*shell.pts[right]
        pt = (inside + shell.pts[outer]) * .5
        pt[1] += .004 * max(0, np.cos(a))
        uv = .5*(np.array(shell.uv[outer]) + (1-t)*np.array(shell.uv[left]) + t*np.array(shell.uv[right]))
        dye = .5*(shell.tint[outer] + (1-t)*shell.tint[left] + t*shell.tint[right])
        course.append(shell.vertex(pt, uv, dye))
    for j in range(sides):
        for tri in [(course[j],course[j+1],sleeve[j]), (course[j+1],sleeve[j+1],sleeve[j])]:
            shell.faces.append(tri if sign > 0 else tri[::-1])
    i = j = 0
    while i < len(seam)-1 or j < sides:
        if i < len(seam)-1 and (j == sides or angles[i+1] <= (j+1)*2*np.pi/sides):
            tri = (seam[i], seam[i+1], course[j])
            i += 1
        else:
            tri = (seam[i], course[j+1], course[j])
            j += 1
        shell.faces.append(tri if sign > 0 else tri[::-1])


def keep_sewn_vertices(shell):
    used = sorted({i for face in shell.faces for i in face})
    indices = {old: new for new, old in enumerate(used)}
    shell.faces = [tuple(indices[i] for i in face) for face in shell.faces]
    shell.pts = [shell.pts[i] for i in used]
    shell.uv = [shell.uv[i] for i in used]
    shell.tint = [shell.tint[i] for i in used]

def make_garment(body, street=False):
    female=body.startswith('female')
    long=body.endswith('long')
    dx=.94 if female else 1.
    dy=.947 if female else 1.
    if street:
        source, data = read_glb(ROOT/'assets/models/characters'/f'{body}.glb')
        skin = source['skins'][0]
        names = [source['nodes'][node]['name'] for node in skin['joints']]
        rest = unpack(source, data, skin['inverseBindMatrices']).reshape(-1,4,4)
        right_wrist = np.linalg.inv(rest[names.index('hand_l')].T)[:3,3] / [dx,dy,dx]
    main,shade,leather,edge=(Surface(uv_per_metre=1.6) for _ in range(4))
    # A single garment from neck to hem: shoulder fall, bloused waist, wider lower skirt.
    low=.19 if long else .73
    body_rows=[(low, .333 if long else .242, .248 if long else .181),
               (low+.025,.332 if long else .241,.247 if long else .183),
               ((low+.86)/2,.294 if long else .235,.217 if long else .18),
               (.856,.225,.177),(.964,.210,.160),(1.04,.186,.145),
               (1.105,.189,.138),(1.18,.203,.145),(1.30,.223,.158),
               (1.40,.232,.156),(1.455,.226,.142),(1.50,.207,.121),
               (1.528,.152,.109),(1.55,.086,.082),(1.565,.078,.076)]
    if street:
        collar_width = 0.012 if not female else 0.0
        body_rows[-2:] = [(1.545,.118+collar_width,.101),(1.548,.105+collar_width,.097)]
    def folds(a,k):
        y = body_rows[k][0]
        # The cloth hangs from the sash. The folded front overlap gathers more
        # material than the side seam and releases it towards the hem.
        drop = np.clip((1.04-y)/(1.04-low), 0, 1)
        flutes = np.cos(6*a + .62*np.sin(2*a) - 1.3*drop + (.4 if female else 0))
        pleat = (.38 + .62*flutes) * (1 + .32*np.sin(3*a + 1))
        return 1 + (.15 if long else .10) * drop**.72 * pleat
    def cloth(a,k):
        # Dye holds in the hollows; the light still follows the mesh normal.
        return gray(.89 + .65*(folds(a,k)-1) + .025*np.sin(a*4+k*.22))
    spine_z = np.interp([r[0] for r in body_rows], [1.4,1.50], [-.016,-.044])
    upright(main,[(0,y,cz,rx,rz) for (y,rx,rz),cz in zip(body_rows,spine_z)],cloth,64,folds)
    armholes = open_armholes(main, body_rows, 64)
    # Solid collar closes the original gap between exposed neck and the torso mesh.
    if street:
        upright(edge,[(0,1.548,-.044,.105+collar_width,.097),(0,1.552,-.044,.106+collar_width,.097),
                      (0,1.579,-.044,.103+collar_width,.096),(0,1.587,-.044,.098+collar_width,.092),
                      (0,1.588,-.044,.070,.067)],gray(.58),64)
    else:
        upright(edge,[(0,1.538,-.048,.099,.093),(0,1.568,-.048,.089,.084),
                      (0,1.583,-.048,.081,.078),(0,1.583,-.048,.070,.068)],gray(.48),36)
    # Cross collar turns from the nape to the waist and continues into the side seam.
    # Compute its depth on the same elliptical section as the shell.
    def front(x,y):
        ry=np.interp(y,[r[0] for r in body_rows],[r[1] for r in body_rows])
        rz=np.interp(y,[r[0] for r in body_rows],[r[2] for r in body_rows])
        cz=np.interp(y,[r[0] for r in body_rows],spine_z)
        return [x,y,cz+rz*np.sqrt(max(.05,1-(x/ry)**2))+.013]
    for path,thick in [([(-.061,1.566),(-.055,1.513),(-.026,1.431),(.008,1.367),(.063,1.295),(.112,1.232),(.150,1.16),(.162,1.093)],.033),
                       ([(.053,1.558),(.054,1.506),(.042,1.449),(.010,1.391),(-.004,1.367)],.026)]:
        if street:
            dense = []
            for a,b in zip(path,path[1:]):
                dense.extend(np.linspace(a,b,max(2,round(np.linalg.norm(np.subtract(b,a))/.009)), endpoint=False))
            path = dense + [path[-1]]
        panel(edge,[front(x-thick/2,y) for x,y in path],[front(x+thick/2,y) for x,y in path],.15,gray(.52))
        welt=[np.array(front(x-thick*.37,y))+[0,0,.0022] for x,y in path]
        edge.tube(welt,[.0025]*len(welt),gray(.88),8)
    # Two knotted cloth fastenings bridge the front overlap; the loop sits above the binding.
    for x,y in [(.074,1.279),(.143,1.167)]:
        strip=[(x-.031,y+.008),(x-.017,y+.005),(x+.013,y-.002),(x+.026,y+.003),
               (x+.028,y-.003),(x+.021,y-.007),(x+.011,y-.006),(x-.022,y+.001)]
        loop=[np.array(front(px,py))+[0,0,.009] for px,py in strip]
        edge.tube(loop,[.0032]*len(loop),gray(.80),8)
        edge.ball(np.array(front(x+.013,y-.003))+[0,0,.009],(.006,.008,.006),gray(.66),12)
    # Weighted sleeves run along the unposed arms, with material sag on the undersides.
    for side in (-1,1):
        sleeve=[(.070,1.423,.085,.092),(.133,1.433,.101,.114),(.198,1.437,.112,.117),(.245,1.437,.110,.112),
                (.318,1.435,.108,.109),(.39,1.430,.105,.106),(.458,1.431,.105,.104),
                (.532,1.437,.110,.110),(.617,1.445,.103,.099),(.692,1.444,.100,.094),
                (.714,1.444,.099,.094),(.714,1.444,.085,.082),(.701,1.444,.061,.061),(.681,1.445,.036,.038),(.680,1.445,.001,.001)]
        def cuff(rows):
            def center(x,y):
                if not street: return [side*x,y,-.047]
                follow = .62*ease(.43,.65,x)
                return [side*x,y+(right_wrist[1]-1.455)*follow,-.047+(right_wrist[2]+.047)*follow]
            return [(center(x,y),[0,ry,0],[0,0,rz]) for x,y,ry,rz in rows]
        if street:
            sleeve = sleeve[:9] + [(.655,1.445,.102,.097)]
        start = len(main.pts)
        first_face = len(main.faces)
        main.rings(cuff(sleeve),lambda a,k:gray(.82+.15*(.5+.5*np.sin(5*a+k*.18))),32,
                   lambda a,k:1+.032*np.sin(6*a+k*.21))
        # Keep coordinates, dye and UVs from the first outside ring to the cuff.
        # The three buried rows used to cross the chest as the arms dropped.
        del main.faces[first_face:first_face + 3 * 2 * 32]
        set_sleeve(main, armholes[side], start + 3 * 33, 32, side)
        if street:
            # One continuous turned cuff. The last body ring and first facing
            # ring have identical vertices and weights, including their folds.
            rows = [sleeve[-1],(.661,1.445,.104,.099),(.705,1.444,.102,.097),
                    (.715,1.444,.099,.094),(.715,1.444,.094,.089),(.700,1.444,.085,.080)]
            lining = cuff(rows)
            for delta,ry,rz in [(-.026,.047,.048),(-.005,.036,.038),(.015,.030,.033),(.024,.024,.027),(.024,.001,.001)]:
                wx,wy,wz = right_wrist
                lining.append(([side*(wx+delta),wy,wz],[0,ry,0],[0,0,rz]))
            edge.rings(lining,lambda a,k:gray(.61 if k < 4 else .32),32,
                       lambda a,k:1+.032*np.sin(6*a+(k+len(sleeve)-1)*.21))
        else:
            edge.rings(cuff([(.659,1.445,.103,.101),(.667,1.445,.105,.102),(.708,1.444,.104,.099),
                             (.717,1.444,.101,.096)]),gray(.53),32)
            edge.rings(cuff([(.703,1.444,.097,.093),(.711,1.444,.094,.091),
                             (.697,1.444,.043,.042),(.736,1.443,.034,.036),(.753,1.443,.030,.031)]),
                       gray(.29),32)
        # Trousers taper into cloth shoes; the cuff covers the shin as the ankle flexes.
        rows=[(.073,.113,-.072,.071,.073),(.114,.114,-.070,.075,.078),(.154,.116,-.07,.071,.075),
              (.21,.117,-.065,.083,.081),(.355,.129,-.070,.087,.09),(.48,.122,-.04,.088,.089),
              (.58,.116,-.025,.091,.097),(.73,.110,-.021,.112,.122),(.88,.106,-.030,.115,.143),
              (1.0,.10,-.035,.11,.128)]
        rows = [r for r in rows if r[0] <= (.355 if long else .88)]
        if not long:
            # The top of each trouser leg sits inside the tunic. Pull it in as
            # it passes the hem so an inward fold never exposes a dark triangle.
            tucked = []
            for y,x,z,rx,rz in rows:
                overlap = np.clip((y-.60)/.18, 0, 1)
                tucked.append((y, x*(1-.14*overlap), z, rx*(1-.26*overlap), rz*(1-.25*overlap)))
            rows = tucked
        upright(shade,[(side*x,y,z,rx,rz) for y,x,z,rx,rz in rows],gray(.92),28,
                lambda a,k:1+.047*np.sin(a*7+k*.28))
        upright(leather,[(side*.115,y,z,rx,rz) for y,z,rx,rz in
                         [(.012,-.014,.076,.150),(.026,-.014,.079,.155),(.056,-.018,.078,.151),
                          (.087,-.037,.072,.128),(.116,-.064,.070,.084),(.184,-.072,.072,.080)]],gray(.85),32)
        upright(edge,[(side*.115,.024,-.014,.08,.156),(side*.115,.035,-.014,.080,.156)],gray(.39),32)
    # A slightly raised woven sash covers the opening where the two front panels overlap.
    upright(edge,[(0,1.031,-.015,.196,.153),(0,1.04,-.015,.199,.154),
                  (0,1.083,-.015,.198,.154),(0,1.096,-.015,.196,.153)],gray(.40),40)
    # All four shapes use the source skin without copying the 16 MB character or its maps.
    writer=Writer()
    raw=next((ROOT/'assets/third_party/quaternius/raw').rglob('Superhero_'+('Female' if female else 'Male')+'_FullBody.gltf'))
    rd=json.loads(raw.read_text());rb=(raw.parent/rd['buffers'][0]['uri']).read_bytes()
    ref=max(rd['meshes'],key=lambda m:rd['accessors'][m['primitives'][0]['attributes']['POSITION']]['count'])['primitives'][0]['attributes']
    xyz=unpack(rd,rb,ref['POSITION'])
    old,ob=read_glb(ROOT/'assets/models/characters'/f'{body}.glb')
    old_skin=old['skins'][0]; a=old_skin['inverseBindMatrices']
    joint_names=[old['nodes'][n]['name'] for n in old_skin['joints']]
    mapping=np.array([joint_names.index(rd['nodes'][n]['name']) for n in rd['skins'][0]['joints']])
    joints=mapping[unpack(rd,rb,ref['JOINTS_0'])]
    weights=unpack(rd,rb,ref['WEIGHTS_0'])
    if weights.dtype.kind!='f':weights=weights/np.iinfo(weights.dtype).max
    shoulder_bones = {sign: [joint_names.index(name) for name in
                       ('spine_03', 'clavicle_' + suffix, 'upperarm_' + suffix)]
                      for sign, suffix in [(1, 'l'), (-1, 'r')]}
    # Use mostly soft nearest weights at moving joints. The skirt below the hips follows both thighs.
    sewn_weights = {}
    def fit(points):
        fitting_skirt = long and points is main.pts
        result=[]
        for start in range(0,len(points),48):
            p=np.asarray(points[start:start+48])
            d=np.sum((p[:,None,:]-xyz[None,:,:])**2,axis=-1)
            idx=np.argpartition(d,8,axis=1)[:,:8]
            for v,ids,dist in zip(p,idx,np.take_along_axis(d,idx,axis=1)):
                # The cuff and collar share their boundary with the robe but
                # occupy different material surfaces. Match their final skin
                # weights exactly, including on the first and last UV vertices.
                seam_key = tuple(v.round(7)) if street else None
                if street and points is edge.pts and seam_key in sewn_weights:
                    result.append(sewn_weights[seam_key])
                    continue
                ws=1/(dist+.00015)
                accum=np.bincount(joints[ids].ravel(),weights=(weights[ids]*ws[:,None]).ravel(),minlength=len(joint_names))
                x, y = abs(v[0]) / dx, v[1] / dy
                if street and x > .54 and 1.23 < y < 1.63:
                    # The sleeve rotates with the forearm. Finger animation must
                    # never drag the open hem through the fixed outer cloth.
                    lower = joint_names.index('lowerarm_l' if v[0]>0 else 'lowerarm_r')
                    influence = ease(.54,.65,x)
                    total = accum.sum()
                    accum *= 1-influence
                    accum[lower] += total*influence
                    if points is edge.pts:
                        radial = np.linalg.norm(v[[1,2]]/[dy,dx] - right_wrist[[1,2]])
                        hand = joint_names.index('hand_l' if v[0]>0 else 'hand_r')
                        wrist_weight = (1-ease(.035,.080,radial))*ease(.62,.66,x)
                        accum *= 1-wrist_weight
                        accum[hand] += total*wrist_weight
                if points is main.pts and .115 < x < .318 and y > 1.26:
                    # Nearest skin changes from chest to upper arm across the
                    # underside of one cloth ring. Distribute the shoulder bend
                    # over the cloth between clavicle and upper arm instead.
                    height = ease(1.26, 1.53, y)
                    arm = ease(.197 - .085*height, .30, x)
                    clavicle = (.24 + .60*height) * (1-arm)
                    blend = ease(.115, .165, x) * ease(1.26, 1.31, y) * (1-ease(.30, .318, x))
                    total = accum.sum()
                    accum *= 1-blend
                    accum[shoulder_bones[1 if v[0] > 0 else -1]] += total*blend*np.array([1-arm-clavicle, clavicle, arm])
                if fitting_skirt and v[1]<.84:
                    # The hem hangs from the pelvis with a little thigh motion, not the nearest shin.
                    accum[:]=0
                    accum[1]=.67
                    left=np.clip(.5+v[0]/.46,0,1)
                    accum[joint_names.index('thigh_l')]=.33*left
                    accum[joint_names.index('thigh_r')]=.33*(1-left)
                top=np.argsort(accum)[-4:][::-1]
                result.append((top,accum[top]/accum[top].sum()))
                if street and points is main.pts:
                    sewn_weights[seam_key] = result[-1]
        return zip(*result)
    node_map={n:i for i,n in enumerate(old_skin['joints'])}
    skin_nodes=[]
    for n in old_skin['joints']:
        node={k:v for k,v in old['nodes'][n].items() if k in ('name','translation','rotation','scale','matrix')}
        children=[node_map[c] for c in old['nodes'][n].get('children',[]) if c in node_map]
        if children:node['children']=children
        skin_nodes.append(node)
    writer.doc['nodes']=skin_nodes
    writer.doc['scenes'][0]['nodes']=[0]
    writer.doc['skins']=[{'joints':list(range(len(skin_nodes))),'skeleton':0,'inverseBindMatrices':writer.acc(unpack(old,ob,a),'<f4','MAT4')}]
    for s in (main,shade,leather,edge):
        s.pts=[p*np.array([dx,dy,dx]) for p in s.pts]
    keep_sewn_vertices(main)
    attrs=[(writer.material(n),s) for n,s in [('Robe',main),('Pants',shade),('Shoes',leather),('Binding',edge)]]
    writer.add('TailoredCoat',attrs,fit)
    writer.save(OUT/f'{"street_cut" if street else "coat"}_{body}.glb')

def weave():
    # A tile spans a piece of the garment. Long slubs and uneven dye uptake
    # remain at portrait distance; individual threads merge in the mip chain.
    size=512; y,x=np.mgrid[0:size,0:size]/size
    tau=2*np.pi
    warp=tau*(x*44+.21*np.sin(tau*(2*y+x))+.12*np.sin(tau*(7*x+y)))
    weft=tau*(y*40+.17*np.sin(tau*(3*x-y)))
    over=.5+.5*np.cos(warp*.5)*np.cos(weft*.5)
    relief=(np.cos(warp)*over+np.cos(weft)*(1-over))*.57
    rng=np.random.default_rng(428)
    dye=np.zeros_like(x)
    for along,across in [(1,1),(1,2),(2,-1),(3,1),(5,-2),(7,1),(1,9),(2,15)]:
        dye += np.sin(tau*(along*x+across*y)+rng.uniform(0,tau)) / np.hypot(along,across)**.68
    slub=np.cos(warp*.5)**12 * (.5+.5*np.cos(tau*(2*y+x)))**4
    val=np.clip(224+4*relief+6*slub+8*dye,0,255).astype('uint8')
    Image.fromarray(val).save(OUT/'dyed_weave.png')
    gx=(np.roll(relief,-1,1)-np.roll(relief,1,1))*.22; gy=(np.roll(relief,-1,0)-np.roll(relief,1,0))*.22
    normal=np.stack((-gx,gy,np.ones_like(gx)),axis=-1); normal/=np.linalg.norm(normal,axis=-1)[:,:,None]
    Image.fromarray(((normal*.5+.5)*255).astype('uint8')).save(OUT/'dyed_weave_normal.png')

if __name__=='__main__':
    for sex in ['male','female']:
        for cut in ['long','short']:
            make_garment(sex+'_'+cut)
    weave()
