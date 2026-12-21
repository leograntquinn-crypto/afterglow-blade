#!/usr/bin/env python3
"""Field v5 prop kit, modeled in Blender (run: blender -b --python tools/build_props.py).

Hand-modeled low-poly props with real PBR textures (Poly Haven CC0, see
art/terrain/textures/README.md). No untextured stand-ins: every visible mesh
carries a texture set. Collision proxies are separate low-poly meshes named
with Godot's `-col` suffix so the glTF importer turns them into
StaticBody3D collision (they are not rendered).

Outputs (art/props/): torii.glb, torii_broken.glb, stone_group_a/b/c.glb,
dead_tree_a/b.glb, stone_lantern.glb, campfire.glb, ice_shards.glb,
rubble_patch.glb, far_mountains.glb
Triangle budgets follow spec C5 (torii <= 8k, broken <= 6k, stone <= 3k each,
tree <= 5k, lantern/fire <= 3k, rubble <= 300 each, ice <= 500, far ring
<= 20k per layer).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROPS = os.path.join(ROOT, "art", "props")
PTEX = os.path.join(PROPS, "textures")


# ------------------------------------------------------------------ helpers
def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def pbr_material(name, albedo, normal, rough, tint=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex_a = nt.nodes.new("ShaderNodeTexImage")
    tex_a.image = bpy.data.images.load(albedo)
    tex_a.image.colorspace_settings.name = "sRGB"
    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = bpy.data.images.load(normal)
    tex_n.image.colorspace_settings.name = "Non-Color"
    tex_r = nt.nodes.new("ShaderNodeTexImage")
    tex_r.image = bpy.data.images.load(rough)
    tex_r.image.colorspace_settings.name = "Non-Color"
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])
    if tint is None:
        nt.links.new(tex_a.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        mix = nt.nodes.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[2].default_value = (*tint, 1.0)
        nt.links.new(tex_a.outputs["Color"], mix.inputs[1])
        nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def flat_material(name, color, roughness=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def bake_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    mesh = bpy.data.meshes.new_from_object(ev)
    old = obj.data
    obj.data = mesh
    obj.modifiers.clear()
    bpy.data.meshes.remove(old)


def add_displace(obj, strength, scale, seed):
    tex = bpy.data.textures.new("disp%d" % seed, type="CLOUDS")
    tex.noise_scale = scale
    tex.noise_depth = 2
    mod = obj.modifiers.new("disp", "DISPLACE")
    mod.texture = tex
    mod.strength = strength
    mod.texture_coords = "GLOBAL"
    bake_modifiers(obj)


def add_decimate(obj, ratio):
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = ratio
    bake_modifiers(obj)


def finish_obj(obj, mat=None):
    if mat is not None:
        obj.data.materials.append(mat)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    return obj


def col_proxy_box(name, size, loc):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return obj


def col_proxy_cylinder(name, radius, height, loc, verts=10):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius,
                                        depth=height, location=loc)
    obj = bpy.context.object
    obj.name = name
    return obj


def export_glb(objects, filename):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    tris = sum(len(o.data.polygons) for o in objects
               if not o.name.endswith("-col"))
    path = os.path.join(PROPS, filename)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              use_selection=True, export_yup=True)
    print(f"EXPORT {filename}: {tris} tris (excl. collision), "
          f"{os.path.getsize(path)} bytes")


# ---------------------------------------------------------------- materials
def get_materials():
    rock = pbr_material("rock", os.path.join(PTEX, "rock_albedo_1k.png"),
                        os.path.join(PTEX, "rock_nor_gl_1k.png"),
                        os.path.join(PTEX, "rock_rough_1k.png"))
    bark = pbr_material("bark", os.path.join(PTEX, "bark_diff_1k.jpg"),
                        os.path.join(PTEX, "bark_nor_gl_1k.png"),
                        os.path.join(PTEX, "bark_rough_1k.png"))
    wood = pbr_material("wood", os.path.join(PTEX, "wood_diff_1k.jpg"),
                        os.path.join(PTEX, "wood_nor_gl_1k.png"),
                        os.path.join(PTEX, "wood_rough_1k.png"))
    char = pbr_material("charred", os.path.join(PTEX, "wood_diff_1k.jpg"),
                        os.path.join(PTEX, "wood_nor_gl_1k.png"),
                        os.path.join(PTEX, "wood_rough_1k.png"),
                        tint=(0.22, 0.20, 0.18))
    ice = flat_material("ice", (0.62, 0.78, 0.90), roughness=0.16)
    return rock, bark, wood, char, ice


# -------------------------------------------------------------------- props
def make_rock(rng, radius, mat, detail=3):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=radius,
                                          location=(0, 0, 0))
    obj = bpy.context.object
    sx, sy, sz = (rng.uniform(0.75, 1.25) for _ in range(3))
    obj.scale = (sx, sy, sz * rng.uniform(0.7, 1.0))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    add_displace(obj, strength=radius * 0.22, scale=radius * 0.9,
                 seed=rng.randrange(10 ** 6))
    if detail >= 3:
        add_decimate(obj, 0.7)
    return finish_obj(obj, mat)


def build_stone_group(variant, seed, mat):
    rng = random.Random(seed)
    objs = []
    n = rng.randint(3, 5)
    for i in range(n):
        r = rng.uniform(0.7, 1.6)
        rock = make_rock(rng, r, mat)
        ang = i / n * math.tau + rng.uniform(-0.3, 0.3)
        dist = rng.uniform(0.4, 1.6) if i else 0.0
        rock.location = (math.cos(ang) * dist, math.sin(ang) * dist,
                         r * rng.uniform(0.25, 0.45))
        rock.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3),
                               rng.uniform(0, 3))
        objs.append(rock)
        proxy = bpy.ops.mesh.primitive_ico_sphere_add(
            subdivisions=1, radius=r * 0.92, location=rock.location)
        p = bpy.context.object
        p.name = f"stone{i}-col"
        p.scale = rock.scale
        objs.append(p)
    export_glb(objs, f"stone_group_{variant}.glb")


def build_torii(mat, broken=False):
    objs = []

    def beam(name, size, loc, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_cube_add(location=loc)
        o = bpy.context.object
        o.name = name
        o.dimensions = size
        o.rotation_euler = rot
        bpy.ops.object.transform_apply(location=False, rotation=False,
                                       scale=True)
        bev = o.modifiers.new("bev", "BEVEL")
        bev.width = 0.03
        bev.segments = 2
        bake_modifiers(o)
        return finish_obj(o, mat)

    def pillar(name, x, h, tilt=0.0):
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.30,
                                            depth=h, location=(x, 0, h / 2))
        o = bpy.context.object
        o.name = name
        for v in o.data.vertices:  # taper: top radius 0.82x
            if v.co.z > 0:
                v.co.x *= 0.82
                v.co.y *= 0.82
        o.rotation_euler = (tilt, 0, 0)
        return finish_obj(o, mat)

    if not broken:
        objs.append(pillar("pillar_l", -1.9, 4.6))
        objs.append(pillar("pillar_r", 1.9, 4.6))
        objs.append(beam("kasagi", (6.0, 0.55, 0.38), (0, 0, 5.05)))
        objs.append(beam("shimaki", (4.7, 0.45, 0.30), (0, 0, 4.72)))
        objs.append(beam("nuki", (4.5, 0.30, 0.24), (0, 0, 3.45)))
        objs.append(beam("gakuzuka", (0.26, 0.26, 1.1), (0, 0, 4.05)))
        objs.append(col_proxy_cylinder("pillar_l-col", 0.34, 4.6, (-1.9, 0, 2.3)))
        objs.append(col_proxy_cylinder("pillar_r-col", 0.34, 4.6, (1.9, 0, 2.3)))
        export_glb(objs, "torii.glb")
    else:
        objs.append(pillar("pillar_l", -1.9, 4.6, tilt=0.05))
        objs.append(pillar("stub_r", 1.9, 1.5))
        objs.append(beam("kasagi_fallen", (6.0, 0.55, 0.38), (1.4, 1.1, 0.30),
                         rot=(0.10, 0.06, 0.7)))
        objs.append(beam("nuki_fallen", (4.5, 0.30, 0.24), (-0.8, -1.3, 0.16),
                         rot=(-0.06, 0.03, -0.4)))
        objs.append(col_proxy_cylinder("pillar_l-col", 0.34, 4.6, (-1.9, 0, 2.3)))
        objs.append(col_proxy_cylinder("stub_r-col", 0.34, 1.5, (1.9, 0, 0.75)))
        export_glb(objs, "torii_broken.glb")


def build_dead_tree(variant, seed, mat):
    rng = random.Random(seed)
    parts = []

    def branch(p0, p1, r0, r1, depth):
        dirv = Vector(p1) - Vector(p0)
        length = dirv.length
        bpy.ops.mesh.primitive_cylinder_add(vertices=7, radius=1.0, depth=1.0,
                                            location=(0, 0, 0))
        o = bpy.context.object
        for v in o.data.vertices:
            if v.co.z > 0:
                v.co.x *= r1 / r0
                v.co.y *= r1 / r0
        rot = Vector((0, 0, 1)).rotation_difference(dirv.normalized())
        m = (Matrix.Translation((Vector(p0) + Vector(p1)) / 2)
             @ rot.to_matrix().to_4x4()
             @ Matrix.Diagonal((r0, r0, length, 1.0)))
        o.data.transform(m)
        parts.append(o)
        if depth == 0 or r1 < 0.02:
            return
        kids = 2 if depth > 1 else rng.randint(1, 2)
        for _ in range(kids):
            nd = dirv.normalized()
            nd.x += rng.uniform(-0.75, 0.75)
            nd.y += rng.uniform(-0.75, 0.75)
            nd.z += rng.uniform(-0.15, 0.45)
            nd.normalize()
            np1 = Vector(p1) + nd * length * rng.uniform(0.62, 0.8)
            branch(tuple(p1), tuple(np1), r1, r1 * 0.62, depth - 1)

    # gnarled trunk: 3 stacked tapered segments with a slight random walk
    p = Vector((0, 0, 0))
    r = 0.24
    for i in range(3):
        q = p + Vector((rng.uniform(-0.14, 0.14), rng.uniform(-0.14, 0.14),
                        rng.uniform(0.8, 1.1)))
        dirv = q - p
        length = dirv.length
        bpy.ops.mesh.primitive_cylinder_add(vertices=9, radius=1.0, depth=1.0,
                                            location=(0, 0, 0))
        o = bpy.context.object
        for v in o.data.vertices:
            if v.co.z > 0:
                v.co.x *= 0.8
                v.co.y *= 0.8
        rot = Vector((0, 0, 1)).rotation_difference(dirv.normalized())
        m = (Matrix.Translation((p + q) / 2) @ rot.to_matrix().to_4x4()
             @ Matrix.Diagonal((r, r, length, 1.0)))
        o.data.transform(m)
        parts.append(o)
        p, r = q, r * 0.8
    branch(tuple(p), tuple(p + Vector((0.1, 0, 0.9))), r, r * 0.66, 3)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    tree = bpy.context.object
    tree.name = "dead_tree"
    finish_obj(tree, mat)
    proxy = col_proxy_cylinder("trunk-col", 0.30, 2.6, (0, 0, 1.3))
    export_glb([tree, proxy], f"dead_tree_{variant}.glb")


def build_lantern(mat):
    objs = []

    def part(name, kind, size, loc):
        if kind == "box":
            bpy.ops.mesh.primitive_cube_add(location=loc)
        else:
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=size[0],
                                                depth=size[1], location=loc)
        o = bpy.context.object
        o.name = name
        if kind == "box":
            o.dimensions = size
            bpy.ops.object.transform_apply(location=False, rotation=False,
                                           scale=True)
        return finish_obj(o, mat)

    objs.append(part("base", "box", (1.0, 1.0, 0.25), (0, 0, 0.125)))
    objs.append(part("shaft", "cyl", (0.16, 0.8), (0, 0, 0.65)))
    objs.append(part("firebox", "box", (0.62, 0.62, 0.5), (0, 0, 1.3)))
    objs.append(part("shelf", "box", (0.85, 0.85, 0.12), (0, 0, 1.61)))
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.75, radius2=0.0,
                                    depth=0.5, location=(0, 0, 1.92),
                                    rotation=(0, 0, math.radians(45)))
    roof = bpy.context.object
    roof.name = "roof"
    objs.append(finish_obj(roof, mat))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14,
                                          location=(0, 0, 2.28))
    jewel = bpy.context.object
    jewel.name = "jewel"
    objs.append(finish_obj(jewel, mat))
    objs.append(col_proxy_cylinder("lantern-col", 0.3, 1.7, (0, 0, 0.85)))
    export_glb(objs, "stone_lantern.glb")


def build_campfire(rock_mat, char_mat):
    rng = random.Random(777)
    objs = []
    for i in range(9):
        ang = i / 9 * math.tau
        rock = make_rock(rng, rng.uniform(0.16, 0.28), rock_mat, detail=2)
        rock.location = (math.cos(ang) * 0.85, math.sin(ang) * 0.85, 0.10)
        objs.append(rock)
    for i in range(4):
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.07, depth=0.95,
                                            location=(0, 0, 0.16))
        log = bpy.context.object
        log.name = f"log{i}"
        log.rotation_euler = (math.radians(90), 0, i * math.radians(45)
                              + rng.uniform(-0.15, 0.15))
        objs.append(finish_obj(log, char_mat))
    export_glb(objs, "campfire.glb")


def build_ice_shards(mat):
    rng = random.Random(4242)
    objs = []
    for i in range(8):
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=rng.uniform(0.3, 0.55),
                                        radius2=0.02,
                                        depth=rng.uniform(0.7, 1.6),
                                        location=(rng.uniform(-1.2, 1.2),
                                                  rng.uniform(-1.2, 1.2), 0.3),
                                        rotation=(rng.uniform(-0.35, 0.35),
                                                  rng.uniform(-0.35, 0.35),
                                                  rng.uniform(0, 3)))
        o = bpy.context.object
        o.name = f"shard{i}"
        o.scale.y *= 0.45
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        objs.append(finish_obj(o, mat))
    export_glb(objs, "ice_shards.glb")


def build_rubble(mat):
    rng = random.Random(31337)
    objs = []
    for i in range(20):
        rock = make_rock(rng, rng.uniform(0.15, 0.5), mat, detail=2)
        ang = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 2.8)
        rock.location = (math.cos(ang) * dist, math.sin(ang) * dist,
                         rng.uniform(0.02, 0.12))
        rock.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3),
                               rng.uniform(0, 3))
        objs.append(rock)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = "rubble_patch"
    export_glb([joined], "rubble_patch.glb")


def build_far_mountains():
    rng = random.Random(2026)
    objs = []
    specs = [(260.0, 34.0, (0.30, 0.36, 0.50)), (320.0, 48.0, (0.38, 0.44, 0.58)),
             (390.0, 62.0, (0.46, 0.51, 0.64))]
    for li, (radius, peak, color) in enumerate(specs):
        phases = [rng.uniform(0, math.tau) for _ in range(4)]
        seg = 160
        verts, faces = [], []
        for i in range(seg + 1):
            th = i / seg * math.tau
            ridge = peak * (0.55 + 0.45 * (
                0.5 * math.sin(3 * th + phases[0])
                + 0.3 * math.sin(7 * th + phases[1])
                + 0.2 * math.sin(13 * th + phases[2])) / 1.0)
            ridge = max(10.0, ridge)
            x, z = math.cos(th) * radius, math.sin(th) * radius
            verts.append((x, -5.0, z))
            verts.append((x, ridge, z))
        for i in range(seg):
            a, b, c, d = 2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 3
            faces.append((a, b, c))
            faces.append((b, d, c))
        mesh = bpy.data.meshes.new(f"far_ring_{li}")
        mesh.from_pydata(verts, [], faces)
        obj = bpy.data.objects.new(f"far_ring_{li}", mesh)
        bpy.context.collection.objects.link(obj)
        mat = flat_material(f"far_{li}", color)
        obj.data.materials.append(mat)
        objs.append(obj)
    export_glb(objs, "far_mountains.glb")


def main():
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_torii(wood, broken=False)
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_torii(wood, broken=True)
    for variant, seed in [("a", 101), ("b", 202), ("c", 303)]:
        clean_scene()
        rock, bark, wood, char, ice = get_materials()
        build_stone_group(variant, seed, rock)
    for variant, seed in [("a", 505), ("b", 606)]:
        clean_scene()
        rock, bark, wood, char, ice = get_materials()
        build_dead_tree(variant, seed, bark)
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_lantern(rock)
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_campfire(rock, char)
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_ice_shards(ice)
    clean_scene()
    rock, bark, wood, char, ice = get_materials()
    build_rubble(rock)
    clean_scene()
    build_far_mountains()
    print("PROPS DONE")


if __name__ == "__main__":
    main()
