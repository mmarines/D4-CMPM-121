# /// script
# requires-python = "==3.13.*"
# dependencies = ["bpy==5.2.*"]
# ///
"""Blender as a library: build the kit, art/dragon_kit.glb and art/dragon_kit.blend.

deno task art      uses Blender 5.2 (the header above)
deno task art:lts  uses Blender 4.5 LTS, for Intel Macs, which Blender 5 dropped
deno task blender  opens art/dragon_kit.blend in the Blender app, to look around

Every piece fills one 1x1 grid cell and is made by a builder function listed in
PIECES (the dragon) or TILES (the ground). The starter's builders all use voxels(),
but a builder can make any geometry: swap one out and the game picks it up by name.

Conventions the game relies on (Blender coordinates, Z up):
  - A cell spans x and y from -0.5 to 0.5. +Y is the direction of travel.
  - Openings must match Kit.OPENINGS in core/kit.gd: the head and tail join the
    body at the back and front, the turn joins the back and the right side.
  - Floors lie with their top at z = 0; everything else stands on z = 0.

All models are generated here. Run deno task art to rebuild both files.
The food mesh is exported separately from the body and tile registries.
"""

from pathlib import Path

import bpy  # first: importing bpy is what makes bmesh and mathutils available
import bmesh
from mathutils import Matrix

# Paths from this file, not the current directory, so the script works from anywhere.
# Build them with pathlib rather than gluing strings together, as Blender's gotchas advise:
# https://docs.blender.org/api/current/info_gotchas_file_paths_and_encoding.html
ART = Path(__file__).resolve().parent.parent / "art"
GLB = ART / "dragon_kit.glb"
BLEND = ART / "dragon_kit.blend"

VOXELS = 4  # voxels per cell edge

MATERIALS = []  # every material, in order; a face's material_index points into this list
PALETTE = {}  # voxel character -> index in MATERIALS; filled in by make_materials()


def reset_scene():
    """Start from an empty file, so nothing from Blender's default scene (cube, camera,
    light) or an earlier run leaks into the kit."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --- Materials ------------------------------------------------------------------


def pbr_material(name, color, metallic=0.0, roughness=0.5, emission=None, strength=1.0):
    """A Principled BSDF using only inputs glTF keeps. Returns its index in MATERIALS.
    Emission above about 1 blooms in the game, because the stage has glow switched on."""
    material = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0):  # 4.x starts without nodes; 5.x always has them and deprecates use_nodes
        material.use_nodes = True
    # Find the node by type, not by its name, which a non-English Blender may translate:
    # https://terminalskills.io/skills/blender-scripting (section 9, Assign materials)
    bsdf = next(node for node in material.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = srgb(color)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:  # glTF keeps a color up to 1 plus a strength (KHR_materials_emissive_strength)
        bsdf.inputs["Emission Color"].default_value = srgb(emission)
        bsdf.inputs["Emission Strength"].default_value = strength
    material.diffuse_color = srgb(color)  # the viewport's solid color, for the GUI
    MATERIALS.append(material)
    return len(MATERIALS) - 1


def srgb(hex_code):
    """A hex color as Blender wants it: linear RGBA."""
    channels = [int(hex_code.lstrip("#")[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels) + (1.0,)


def make_materials():
    PALETTE.update({
        # Existing materials
        "r": pbr_material("Rice", "#f5f0e1", roughness=0.85),
        "x": pbr_material("Rice Grain Gray", "#c5beb2", roughness=0.9),
        "X": pbr_material("Rice Grain Light Gray", "#ded8cd", roughness=0.9),
        "n": pbr_material("Nori", "#20382b", roughness=0.7),
        "s": pbr_material("Salmon", "#fa8067", roughness=0.35),
        "f": pbr_material("Salmon Stripe", "#ffd2b8", roughness=0.4),
        "e": pbr_material("Eye", "#171717", roughness=0.3),
        "w": pbr_material("Wood", "#c99a65", roughness=0.85),
        "g": pbr_material("Wood Grain", "#b88755", roughness=0.85),
        "b": pbr_material("Board Rim", "#795333", roughness=0.65),
        "o": pbr_material("Ingredient", "#ff6949", roughness=0.35),

        # Tuna
        "t": pbr_material("Tuna", "#b52e45", roughness=0.35),
        "T": pbr_material("Tuna Stripe", "#df6274", roughness=0.4),

        # Tamago
        "a": pbr_material("Tamago", "#f2c94c", roughness=0.55),
        "A": pbr_material("Tamago Layer", "#d9a62e", roughness=0.6),

        # Ebi
        "p": pbr_material("Shrimp", "#ffe1cf", roughness=0.4),
        "P": pbr_material("Shrimp Stripe", "#ed846e", roughness=0.4),

        # Wasabi
        "v": pbr_material("Wasabi", "#8ebf45", roughness=0.75),
        "V": pbr_material("Wasabi Highlight", "#b8dd76", roughness=0.65),
        "k": pbr_material("Wasabi Shadow", "#56832f", roughness=0.8),

        # Masago power-up
        "i": pbr_material(
            "Masago", "#ff6a2a",
            roughness=0.3,
        ),
        "I": pbr_material(
            "Masago Highlight", "#ffb15a",
            roughness=0.28,
        ),
        "j": pbr_material(
            "Golden Powerup", "#ffd447",
            roughness=0.3,
            emission="#ffb52e",
            strength=1.5,
        ),

        # Sticky rice power-up
        "q": pbr_material(
            "Sticky Rice", "#fff8e7",
            roughness=0.65,
        ),
        "Q": pbr_material(
            "Rice Shadow", "#d9cdb4",
            roughness=0.8,
        ),
        "m": pbr_material(
            "Sticky Rice Glow", "#9de8ff",
            roughness=0.3,
            emission="#9de8ff",
            strength=1.5,
        ),
    })


# --- Builders: each adds one piece's geometry to a bmesh ------------------------------
# bmesh builds meshes from data alone, with no edit mode or selection involved; Blender
# calls it the best way to create and edit faces:
# https://docs.blender.org/api/current/info_gotchas_meshes.html


def voxels(bm, layers, below_ground=0):
    """Add one cube per palette character. Each layer is a top-down view of the cell,
    from the ground up: the top row is the front (+Y), the bottom row is the back."""
    for z, layer in enumerate(layers):
        for row, line in enumerate(layer.split()):
            for column, char in enumerate(line):
                if char not in PALETTE:
                    continue
                center = (
                    (column + 0.5) / VOXELS - 0.5,
                    0.5 - (row + 0.5) / VOXELS,
                    (z - below_ground + 0.5) / VOXELS,
                )
                cube = bmesh.ops.create_cube(bm, size=1 / VOXELS, matrix=Matrix.Translation(center))
                for face in {f for v in cube["verts"] for f in v.link_faces}:
                    face.material_index = PALETTE[char]


def box(bm, material, center, dimensions):
    """A rectangular piece with explicit dimensions in grid-cell units."""
    transform = Matrix.Translation(center) @ Matrix.Diagonal((*dimensions, 1.0))
    cube = bmesh.ops.create_cube(bm, size=1.0, matrix=transform)
    for face in {f for v in cube["verts"] for f in v.link_faces}:
        face.material_index = PALETTE[material]

def rotated_box(bm, material, center, dimensions, angle, axis):
    """Create a rectangular detail with a custom rotation."""

    transform = (
        Matrix.Translation(center)
        @ Matrix.Rotation(angle, 4, axis)
        @ Matrix.Diagonal((*dimensions, 1.0))
    )

    cube = bmesh.ops.create_cube(
        bm,
        size=1.0,
        matrix=transform,
    )

    for face in {f for v in cube["verts"] for f in v.link_faces}:
        face.material_index = PALETTE[material]

def rice_grain_details(bm):
    """Generate randomly angled rice grains on all four sides."""

    import random
    import math

    rng = random.Random(121)

    for side in range(4):
        for row in range(4):
            for column in range(5):

                horizontal = (
                    -0.28
                    + column * 0.14
                    + rng.uniform(-0.025, 0.025)
                )

                z = (
                    0.04
                    + row * 0.065
                    + rng.uniform(-0.012, 0.012)
                )

                width = rng.uniform(0.055, 0.095)
                height = rng.uniform(0.025, 0.045)
                depth = 0.018

                material = rng.choice(["x", "X", "X"])

                # Random grain rotation
                angle = math.radians(rng.uniform(-15, 15))

                if side == 0:
                    # Left
                    center = (-0.364, horizontal, z)
                    dimensions = (depth, width, height)
                    axis = "X"

                elif side == 1:
                    # Right
                    center = (0.364, horizontal, z)
                    dimensions = (depth, width, height)
                    axis = "X"

                elif side == 2:
                    # Front
                    center = (horizontal, 0.364, z)
                    dimensions = (width, depth, height)
                    axis = "Y"

                else:
                    # Back
                    center = (horizontal, -0.364, z)
                    dimensions = (width, depth, height)
                    axis = "Y"

                rotated_box(
                    bm,
                    material,
                    center,
                    dimensions,
                    angle,
                    axis,
                )

def mini_rice_grain_details(bm):
    """Smaller rice details for collectible sushi."""
    grains = [
        (-0.14, -0.10, 0.192, 0.05, 0.025, 0.01),
        (0.00, -0.12, 0.192, 0.055, 0.025, 0.01),
        (0.12, -0.04, 0.192, 0.045, 0.025, 0.01),
        (-0.10, 0.03, 0.192, 0.05, 0.025, 0.01),
        (0.02, 0.04, 0.192, 0.055, 0.025, 0.01),
        (0.12, 0.12, 0.192, 0.045, 0.025, 0.01),

        (-0.225, -0.06, 0.10, 0.01, 0.045, 0.03),
        (0.225, 0.02, 0.14, 0.01, 0.045, 0.03),
        (0.00, 0.225, 0.11, 0.05, 0.01, 0.03),
        (-0.05, -0.225, 0.14, 0.05, 0.01, 0.03),
    ]

    for x, y, z, sx, sy, sz in grains:
        box(bm, "x", (x, y, z), (sx, sy, sz))

def ellipsoid(bm, material, center, dimensions, subdivisions=2):
    """Create a low-poly rounded shape with custom dimensions."""
    transform = (
        Matrix.Translation(center)
        @ Matrix.Diagonal((*dimensions, 1.0))
    )

    sphere = bmesh.ops.create_icosphere(
        bm,
        subdivisions=subdivisions,
        radius=0.5,
        matrix=transform,
    )

    for face in {f for v in sphere["verts"] for f in v.link_faces}:
        face.material_index = PALETTE[material]

def sushi_topping(bm, ingredient):
    """Build a topping while preserving the standard segment dimensions."""

    if ingredient == "salmon":
        box(bm, "s", (0, 0, 0.36), (0.72, 0.72, 0.16))

        for y in (-0.26, 0.26):
            box(bm, "f", (0, y, 0.446), (0.64, 0.045, 0.012))

    elif ingredient == "tuna":
        box(bm, "t", (0, 0, 0.36), (0.72, 0.72, 0.16))

        for y in (-0.27, 0.27):
            box(bm, "T", (0, y, 0.446), (0.58, 0.025, 0.012))

    elif ingredient == "tamago":
        box(bm, "a", (0, 0, 0.36), (0.72, 0.72, 0.16))

        # Layered egg texture on the sides
        for x in (-0.361, 0.361):
            for z in (0.32, 0.38):
                box(bm, "A", (x, 0, z), (0.006, 0.72, 0.012))

        for y in (-0.26, 0.26):
            box(bm, "A", (0, y, 0.446), (0.60, 0.035, 0.012))

    elif ingredient == "ebi":
        box(bm, "p", (0, 0, 0.36), (0.72, 0.72, 0.16))

        # Pink stripes across the shrimp
        for y in (-0.29, -0.17, 0.17, 0.29):
            box(bm, "P", (0, y, 0.446), (0.66, 0.065, 0.012))

    else:
        raise ValueError(f"Unknown sushi ingredient: {ingredient}")


def sushi_segment(
    bm,
    openings,
    head=False,
    tail=False,
    ingredient="salmon",
):
    """Build one sushi segment with a selectable ingredient."""

    # Rice base
    box(bm, "r", (0, 0, 0.14), (0.72, 0.72, 0.28))
    rice_grain_details(bm)

    # Ingredient-specific topping
    sushi_topping(bm, ingredient)

    # Nori belt
    box(bm, "n", (0, 0, 0.452), (0.76, 0.19, 0.024))

    for x in (-0.37, 0.37):
        box(bm, "n", (x, 0, 0.22), (0.02, 0.19, 0.44))

    # Connections between neighboring segments
    for dx, dy in openings:
        if dx:
            box(
                bm, "n",
                (dx * 0.44, 0, 0.11),
                (0.12, 0.19, 0.22),
            )

            for y in (-0.1225, 0.1225):
                box(
                    bm, "n",
                    (dx * 0.43, y, 0.11),
                    (0.14, 0.055, 0.22),
                )

        else:
            box(
                bm, "n",
                (0, dy * 0.43, 0.11),
                (0.30, 0.14, 0.22),
            )

    # Head eyes
    if head:
        for x in (-0.23, 0.23):
            box(
                bm, "e",
                (x, 0.25, 0.475),
                (0.13, 0.13, 0.07),
            )

    # Tail cap
    if tail:
        box(
            bm, "n",
            (0, -0.40, 0.11),
            (0.28, 0.08, 0.22),
        )

# Salmon

def build_head(bm):
    sushi_segment(bm, [(0, -1)], head=True)


def build_straight(bm):
    sushi_segment(bm, [(0, -1), (0, 1)])


def build_turn(bm):
    sushi_segment(bm, [(0, -1), (1, 0)])


def build_tail(bm):
    sushi_segment(bm, [(0, 1)], tail=True)


# Tuna

def build_tuna_straight(bm):
    sushi_segment(
        bm, [(0, -1), (0, 1)],
        ingredient="tuna",
    )


def build_tuna_turn(bm):
    sushi_segment(
        bm, [(0, -1), (1, 0)],
        ingredient="tuna",
    )


def build_tuna_tail(bm):
    sushi_segment(
        bm, [(0, 1)],
        tail=True,
        ingredient="tuna",
    )


# Tamago

def build_tamago_straight(bm):
    sushi_segment(
        bm, [(0, -1), (0, 1)],
        ingredient="tamago",
    )


def build_tamago_turn(bm):
    sushi_segment(
        bm, [(0, -1), (1, 0)],
        ingredient="tamago",
    )


def build_tamago_tail(bm):
    sushi_segment(
        bm, [(0, 1)],
        tail=True,
        ingredient="tamago",
    )


# Ebi

def build_ebi_straight(bm):
    sushi_segment(
        bm, [(0, -1), (0, 1)],
        ingredient="ebi",
    )


def build_ebi_turn(bm):
    sushi_segment(
        bm, [(0, -1), (1, 0)],
        ingredient="ebi",
    )


def build_ebi_tail(bm):
    sushi_segment(
        bm, [(0, 1)],
        tail=True,
        ingredient="ebi",
    )


def sushi_food(bm, ingredient):
    """A small standalone nigiri collectible."""

    toppings = {
        "salmon": ("s", "f"),
        "tuna": ("t", "T"),
        "tamago": ("a", "A"),
        "ebi": ("p", "P"),
    }

    topping, stripe = toppings[ingredient]

    # Small rice base
    box(bm, "r", (0, 0, 0.10), (0.46, 0.46, 0.20))
    mini_rice_grain_details(bm)

    # Sushi topping
    box(bm, topping, (0, 0, 0.27), (0.50, 0.50, 0.14))

    # Ingredient details
    stripe_positions = (
        (-0.18, -0.08, 0.08, 0.18)
        if ingredient == "ebi"
        else (-0.16, 0.16)
    )

    for y in stripe_positions:
        box(bm, stripe, (0, y, 0.346), (0.44, 0.035, 0.012))

    # Small nori belt
    box(bm, "n", (0, 0, 0.353), (0.52, 0.10, 0.02))

    for x in (-0.26, 0.26):
        box(bm, "n", (x, 0, 0.17), (0.02, 0.10, 0.34))


def build_food(bm):
    sushi_food(bm, "salmon")


def build_tuna_food(bm):
    sushi_food(bm, "tuna")


def build_tamago_food(bm):
    sushi_food(bm, "tamago")


def build_ebi_food(bm):
    sushi_food(bm, "ebi")


def build_wasabi(bm):
    """A stylized layered mound of green wasabi."""

    # Dark green base
    box(bm, "k", (0, 0, 0.055), (0.58, 0.58, 0.11))

    # Lower mound
    box(bm, "v", (0, 0, 0.17), (0.48, 0.48, 0.12))

    # Middle mound
    box(bm, "v", (0.02, -0.02, 0.28), (0.36, 0.36, 0.10))

    # Upper mound
    box(bm, "V", (-0.02, 0.02, 0.375), (0.25, 0.25, 0.09))

    # Tip
    box(bm, "V", (0.025, 0.025, 0.46), (0.13, 0.13, 0.08))

    # Small textured pieces around the mound
    for x, y in (
        (-0.20, -0.16),
        (0.20, 0.13),
        (-0.13, 0.20),
        (0.14, -0.20),
    ):
        box(bm, "V", (x, y, 0.15), (0.09, 0.09, 0.08))

def build_masago(bm):
    """Masago gunkan sushi: double score and double growth power-up."""

    import math

    # Rice base
    box(bm, "r", (0, 0, 0.11), (0.54, 0.54, 0.22))

    # Nori wrap around the outside
    for x in (-0.29, 0.29):
        box(bm, "n", (x, 0, 0.21), (0.04, 0.62, 0.42))
    for y in (-0.29, 0.29):
        box(bm, "n", (0, y, 0.21), (0.54, 0.04, 0.42))

    # Slight rice top inside the wrap
    box(bm, "r", (0, 0, 0.27), (0.50, 0.50, 0.08))

    # Masago eggs: lots of smaller eggs than ikura
    rings = [
        (0.00, 1, 0.00),
        (0.10, 6, 0.34),
        (0.18, 10, 0.39),
        (0.25, 14, 0.43),
    ]

    for radius, count, z in rings:
        if count == 1:
            ellipsoid(bm, "I", (0, 0, z), (0.08, 0.08, 0.08), subdivisions=1)
            continue

        for index in range(count):
            angle = 2 * math.pi * index / count
            material = "I" if index % 4 == 0 else "i"
            ellipsoid(
                bm,
                material,
                (radius * math.cos(angle), radius * math.sin(angle), z),
                (0.075, 0.075, 0.075),
                subdivisions=1,
            )

    # A few eggs on top for a piled-up look
    for x, y, z, mat in (
        (-0.06, -0.04, 0.50, "I"),
        (0.06, -0.03, 0.51, "i"),
        (-0.02, 0.07, 0.52, "I"),
        (0.07, 0.05, 0.49, "i"),
    ):
        ellipsoid(bm, mat, (x, y, z), (0.075, 0.075, 0.075), subdivisions=1)

    # Glowing gold power-up ring near the base
    for x in (-0.315, 0.315):
        box(bm, "j", (x, 0, 0.12), (0.012, 0.63, 0.05))
    for y in (-0.315, 0.315):
        box(bm, "j", (0, y, 0.12), (0.63, 0.012, 0.05))

def build_sticky_rice(bm):
    """Sticky rice mound: magnet power-up for adjacent food pickup."""

    import math
    import random

    rng = random.Random(121)

    # Main mound
    ellipsoid(
        bm, "q",
        (0, 0, 0.23),
        (0.64, 0.64, 0.46),
    )

    # Upper mound
    ellipsoid(
        bm, "q",
        (0, 0, 0.37),
        (0.44, 0.44, 0.34),
    )

    # Individual rice grains around the mound
    layers = [
        (0.25, 0.15, 12),
        (0.25, 0.27, 12),
        (0.19, 0.39, 10),
        (0.10, 0.49, 6),
    ]

    for radius, z, count in layers:
        for index in range(count):
            angle = 2 * math.pi * index / count + rng.uniform(-0.12, 0.12)
            x = radius * math.cos(angle)
            y = radius * math.sin(angle)
            material = "Q" if rng.random() < 0.2 else "q"

            ellipsoid(
                bm,
                material,
                (x, y, z),
                (0.14, 0.085, 0.075),
                subdivisions=1,
            )

    # Top grains
    for x, y in (
        (-0.05, 0),
        (0.05, 0),
        (0, 0.06),
    ):
        ellipsoid(
            bm, "q",
            (x, y, 0.535),
            (0.13, 0.08, 0.065),
            subdivisions=1,
        )

    # Cyan glowing ring to signal “magnet”
    for index in range(16):
        angle = 2 * math.pi * index / 16
        ellipsoid(
            bm, "m",
            (
                0.36 * math.cos(angle),
                0.36 * math.sin(angle),
                0.035,
            ),
            (0.13, 0.13, 0.07),
            subdivisions=1,
        )

def build_floor(bm):
    voxels(bm, ["""
        wwww
        gggg
        wwww
        wwww
        """], below_ground=1)


def build_wall(bm):
    voxels(bm, ["""
        bbbb
        bbbb
        bbbb
        bbbb
        """, """
        wwww
        gggg
        wwww
        wwww
        """])


PIECES = {
    # Salmon
    "head": build_head,
    "straight": build_straight,
    "turn": build_turn,
    "tail": build_tail,

    # Tuna
    "tuna_straight": build_tuna_straight,
    "tuna_turn": build_tuna_turn,
    "tuna_tail": build_tuna_tail,

    # Tamago
    "tamago_straight": build_tamago_straight,
    "tamago_turn": build_tamago_turn,
    "tamago_tail": build_tamago_tail,

    # Ebi
    "ebi_straight": build_ebi_straight,
    "ebi_turn": build_ebi_turn,
    "ebi_tail": build_ebi_tail,
}

TILES = {
    "floor": build_floor,
    "wall": build_wall,
}

COLLECTIBLES = {
    "food": build_food,
    "tuna_food": build_tuna_food,
    "tamago_food": build_tamago_food,
    "ebi_food": build_ebi_food,

    # Power-ups
    "wasabi": build_wasabi,
    "masago": build_masago,
    "sticky_rice": build_sticky_rice,
}


# --- Objects and layout ---------------------------------------------------------


def make_object(scene, name, build, location=(0, 0, 0)):
    """Run a builder on a fresh bmesh and turn the result into a mesh object called name.
    The game uses only the mesh; location just spreads the kit out for model viewers."""
    bm = bmesh.new()
    build(bm)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    # Keep only the materials this object uses, renumbering faces to match.
    used = sorted({p.material_index for p in mesh.polygons})
    mesh.polygons.foreach_set("material_index", [used.index(p.material_index) for p in mesh.polygons])
    for index in used:
        mesh.materials.append(MATERIALS[index])
    # bpy.data creates the object directly; bpy.ops.mesh.primitive_*_add would depend on
    # the active object and selection, which an operator reads from the context:
    # https://docs.blender.org/api/current/info_gotchas_operators.html
    obj = bpy.data.objects.new(name, mesh)
    # Blender quietly changes a name that is too long or already taken, and the game
    # finds pieces by name, so fail loudly instead:
    # https://docs.blender.org/api/current/info_gotchas_internal_data_and_python_objects.html
    if obj.name != name:
        raise ValueError(f"Blender renamed {name!r} to {obj.name!r}; pick a shorter, unique name")
    obj.location = location
    scene.collection.objects.link(obj)


def lay_out_kit(scene):
    """Arrange all models into a compact asset catalog."""

    spacing = 1.5

    # Salmon, tuna, tamago, and ebi body pieces
    rows = [
        ["head", "straight", "turn", "tail"],
        ["tuna_straight", "tuna_turn", "tuna_tail"],
        ["tamago_straight", "tamago_turn", "tamago_tail"],
        ["ebi_straight", "ebi_turn", "ebi_tail"],
    ]

    for row, names in enumerate(rows):
        for column, name in enumerate(names):
            make_object(
                scene,
                name,
                PIECES[name],
                location=(
                    column * spacing,
                    -row * spacing,
                    0,
                ),
            )

    # Collectibles
    for column, (name, build) in enumerate(COLLECTIBLES.items()):
        make_object(
            scene,
            name,
            build,
            location=(column * spacing, -4 * spacing, 0),
        )

    # Board tiles
    for column, (name, build) in enumerate(TILES.items()):
        make_object(
            scene,
            name,
            build,
            location=(column * spacing, -5 * spacing, 0),
        )


# --- Export ---------------------------------------------------------------------


def export():
    """Write the .glb the game loads, then the .blend for the Blender app.
    glTF export has no data API, only an operator, so every option that could depend
    on what is selected or active is spelled out. These match the steps in the docstring.
    Enum values such as 'GLB' get single quotes, Blender's own style:
    https://docs.blender.org/api/current/info_best_practice.html"""
    bpy.ops.export_scene.gltf(
        filepath=str(GLB),
        export_format='GLB',
        use_selection=False,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
    )
    # No art/dragon_kit.blend1 backup: the script is the backup, and the next run rewrites this.
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))


def main():
    reset_scene()
    make_materials()
    lay_out_kit(bpy.context.scene)
    export()
    print(f"Built {GLB.name} and {BLEND.name} with Blender {bpy.app.version_string}")


# Run only as a script, not when another file imports this one for its builders:
# https://docs.python.org/3/library/__main__.html
if __name__ == "__main__":
    main()
