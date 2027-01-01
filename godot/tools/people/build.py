"""Makes the people as res://people/*.glb and people.json. See the README for where the sources come from.

  python3 godot/tools/people/build.py makehuman/data mpfb/rigs/standard [name ...]
"""
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.normpath(os.path.join(HERE, '../../people'))
LEVELS = [1.0, 0.24, 0.065] # share of the triangles, for near, middling and far


def shade(piece, rays=40, reach=0.28):
    """How open to the sky and street each vertex is, from 0 to 1."""
    import numpy as np
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(piece.v.tolist(), piece.f)
    rng = np.random.default_rng(1)
    ways = rng.normal(size=(rays, 3))
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    out = np.ones(len(piece.v))
    normals = piece.normals()
    for i, (p, n) in enumerate(zip(piece.v, normals)):
        start = Vector(p + n * 0.004)
        shut = 0.0
        for way in ways:
            way = way + n * 1.02
            hit = tree.ray_cast(start, Vector(way).normalized(), reach)
            if hit[0] is not None:
                shut += 1 - hit[3] / reach * 0.7
        out[i] = 1 - shut / rays
    return out


def make(data, rigs, index):
    import bpy
    import numpy as np
    from mathutils import Matrix, Quaternion

    from body import BONES, PARTS, PHONE, Body, Source, join, thin
    import arrest
    from cast import CAST, SCENE, dress, mix
    from dress import branch_end
    from move import FPS, PARENT, Mover

    who = (CAST + SCENE)[index]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    body = Body(Source(data, rigs), mix(who['kind'], 0, who['race'], who['weight'], who['muscle'], who['old']), who['height'])
    pieces, _ = dress(body, who)

    bones = bpy.data.armatures.new('Bones')
    rig = bpy.data.objects.new('Rig', bones)
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name in BONES:
        bone = bones.edit_bones.new(name)
        bone.head = body.heads[name]
        bone.tail = body.heads[name] + np.array([0, 0.06, 0]) # all alike, so that turns need no converting
        if name in PARENT:
            bone.parent = bones.edit_bones[PARENT[name]]
    bpy.ops.object.mode_set(mode='OBJECT')

    material = bpy.data.materials.new('person')
    counts = []
    for level, share in enumerate(LEVELS):
        # Small things that nobody sees from far off are left out.
        some = pieces if level == 0 else [thin(p, max(12, int(sum(len(f) - 2 for f in p.f) * share))) for p in pieces if not (level == 2 and p.part == PHONE)]
        whole = join(some)
        if level == 0:
            near, light = whole, shade(whole)
        from scipy.spatial import cKDTree
        open_ = light if level == 0 else light[cKDTree(near.v).query(whole.v)[1]]
        mesh = bpy.data.meshes.new(f'Level{level}')
        mesh.from_pydata(whole.v.tolist(), [], whole.f)
        mesh.polygons.foreach_set('use_smooth', [True] * len(mesh.polygons))
        corners = np.zeros(len(mesh.loops), int)
        mesh.loops.foreach_get('vertex_index', corners)
        # Where each vertex is at rest, for creases and seams that stay put on the cloth. V is upside down in glTF.
        for name, pair in (('UVMap', (whole.v[:, 0], 1 - whole.v[:, 2])), ('Second', (whole.v[:, 1], 1 - (whole.parts + 0.5) / PARTS))):
            mesh.uv_layers.new(name=name).data.foreach_set('uv', np.stack(pair, 1)[corners].astype('f4').ravel())
        colour = mesh.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        seen = np.sqrt(np.clip(whole.c, 0, 1))
        colour.data.foreach_set('color', np.hstack([seen, open_[:, None]]).astype('f4').ravel())
        mesh.materials.append(material)
        thing = bpy.data.objects.new(f'Level{level}', mesh)
        scene.collection.objects.link(thing)
        for i, name in enumerate(BONES):
            group = thing.vertex_groups.new(name=name)
            for v in np.nonzero(whole.w[:, i] > 0.01)[0]:
                group.add([int(v)], float(whole.w[v, i]), 'REPLACE')
        thing.parent = rig
        thing.modifiers.new('Rig', 'ARMATURE').object = rig
        mesh.calc_loop_triangles()
        counts.append(len(mesh.loop_triangles))

    mover = Mover(body, 0.13 if who['bag'] == 'pack' else 0.0)
    stroll = who['walk'] or {}
    clips = {
        'walk': mover.walk(**stroll), 'walk_phone': mover.walk(**{**stroll, 'phone': True}), 'run': mover.run(),
        'idle': mover.idle(), 'idle_phone': mover.idle(phone=True), 'idle_pockets': mover.idle(pockets=True),
        'fall': mover.fall(), 'get_up': mover.get_up(),
    }
    if who['job']:
        clips = {name: clips[name] for name in ('walk', 'run', 'idle')}
        # The other one of the two, to hold on to: only his measurements matter.
        him = next(p for p in SCENE if p['job'] == 'suspect')
        other = Mover(Body(Source(data, rigs), mix(him['kind'], 0, him['race'], him['weight'], him['muscle'], him['old']), him['height']))
        if who['job'] == 'firefighter':
            clips['hose'] = mover.hose()
            clips['hose_walk'] = mover.hose_walk(seconds=1.0, speed=1.5, wide=0.11)
        elif who['job'] == 'officer':
            clips['arrest'] = arrest.moved(arrest.officer(mover, arrest.Shadow(other, arrest.suspect(other))), mover, *arrest.STANCE), 0.0
            clips['detain'] = arrest.moved(arrest.calm_officer(mover, arrest.Shadow(other, arrest.calm_suspect(other))), mover, *arrest.CALM_STANCE), 0.0
            clips['get_out'] = arrest.moved(arrest.get_out(mover), mover, *arrest.BY_CAR), 0.0
        else:
            clips['arrest'] = arrest.suspect(mover), 0.0
            clips['detain'] = arrest.calm_suspect(mover), 0.0
            clips['sit'] = arrest.sitting(mover), 0.0
    rig.animation_data_create()
    speeds = {}
    for name, (poses, speed) in clips.items():
        speeds[name] = round(float(speed), 3)
        loops = name not in ('fall', 'get_up', 'arrest', 'detain', 'get_out')
        gap = {'run': 1 / 1.5}.get(name, 2 if name.startswith('idle') or name in ('sit', 'hose') else 1)
        action = bpy.data.actions.new(name)
        rig.animation_data.action = action
        last = {}
        for i, pose in enumerate(poses + poses[:1] if loops else poses):
            turns, hips = pose if isinstance(pose, tuple) else mover.solve(pose)
            for bone in BONES:
                parent = PARENT.get(bone)
                local = turns[parent].T @ turns[bone] if parent else turns[bone]
                q = Matrix(local.tolist()).to_quaternion()
                if bone in last and q.dot(last[bone]) < 0:
                    q.negate()
                last[bone] = q
                pb = rig.pose.bones[bone]
                pb.rotation_quaternion = q
                pb.keyframe_insert('rotation_quaternion', frame=i * gap)
            pelvis = rig.pose.bones['pelvis']
            pelvis.location = hips - body.heads['pelvis']
            pelvis.keyframe_insert('location', frame=i * gap)
    path = f"{OUT}/{who['name']}.glb"
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', export_yup=True, export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=False,
        export_optimize_animation_size=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_influence_nb=4, export_def_bones=False,
        export_materials='EXPORT', export_rest_position_armature=True)
    keep = {k: who[k] for k in ('name', 'skin', 'hairs', 'tops', 'bottoms', 'cloth', 'zip', 'long')}
    if who['job'] == 'firefighter':
        end = branch_end(body)
        keep['branch'] = [round(float(x), 4) for x in (end[0], end[2], -end[1])] # the nozzle at rest, as Godot has it
    return {**keep, 'height': who['height'], 'speeds': speeds, 'triangles': counts, 'size': os.path.getsize(path)}


def draw_badge():
    """POLICE, for the officer's vest, in white on blue."""
    from PIL import Image, ImageDraw, ImageFont
    font = subprocess.run(['fc-match', '-f', '%{file}', 'Liberation Sans:bold'], capture_output=True, text=True).stdout
    badge = Image.new('RGB', (512, 128), (12, 32, 92))
    draw = ImageDraw.Draw(badge)
    draw.rectangle([5, 5, 506, 122], outline=(225, 228, 232), width=5)
    draw.text((256, 66), 'POLICE', font=ImageFont.truetype(font, 112), fill=(240, 242, 245), anchor='mm')
    badge.save(f'{OUT}/police.png')


def make_apart(data, rigs, index):
    """Each person in a Blender of their own."""
    done = subprocess.run([sys.executable, __file__, data, rigs, f'--one={index}'], capture_output=True, text=True)
    lines = [line for line in done.stdout.splitlines() if line.startswith('MADE ')]
    if not lines:
        raise RuntimeError(done.stdout[-1000:] + done.stderr[-3000:])
    return json.loads(lines[0][5:])


if __name__ == '__main__':
    from arrest import BY_CAR, CALM_EVENTS, CALM_LENGTH, CALM_STANCE, EVENTS, LENGTH, OUT_EVENTS, OUT_LENGTH, STANCE
    from cast import CAST, HATS, SCENE
    data, rigs, *names = sys.argv[1:]
    os.makedirs(OUT, exist_ok=True)
    if names and names[0].startswith('--one='):
        print('\nMADE ' + json.dumps(make(data, rigs, int(names[0][6:]))))
        sys.exit()
    jobs = [i for i, who in enumerate(CAST + SCENE) if not names or who['name'] in names]
    with ThreadPoolExecutor(4) as pool:
        made = list(pool.map(lambda i: make_apart(data, rigs, i), jobs))
    for m in made:
        print(m['name'], m['triangles'], m['speeds'], m.pop('size') // 1024, 'KB')
    scene = [m for m in made if m['name'] in [who['name'] for who in SCENE]]
    # People made on their own take the place of those of the same name.
    book = json.load(open(f'{OUT}/people.json')) if names else {'hats': HATS}
    for part, some in (('cast', [m for m in made if m not in scene]), ('scene', scene)):
        kept = [m for m in book.get(part, []) if m['name'] not in [m['name'] for m in some]]
        book[part] = kept + some if names else some
    # When things happen in the arrest, and where the officer stands for it: x to the car's right, y ahead of it.
    if scene:
        draw_badge()
    book['arrest'] = {'length': LENGTH, 'events': EVENTS, 'stance': STANCE, 'out_length': OUT_LENGTH, 'out': OUT_EVENTS, 'by_car': BY_CAR,
                      'calm': {'length': CALM_LENGTH, 'events': CALM_EVENTS, 'stance': CALM_STANCE}}
    json.dump(book, open(f'{OUT}/people.json', 'w'), indent=1)
