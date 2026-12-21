# Field v5 terrain textures — sources & processing

All source maps are from [Poly Haven](https://polyhaven.com), licensed **CC0**
(public domain; https://polyhaven.com/license). Downloaded 2026-12-21 via the
Poly Haven API at 2K. Layer order in the terrain Texture2DArrays follows
`shaders/terrain_v5.gdshader`: L0 snow / L1 cracked rock / L2 frozen dirt /
L3 dry grass.

| Layer | Poly Haven asset | Files (as downloaded) | Albedo gain* | Mean luminance after gain |
|---|---|---|---|---|
| L0 snow | `snow_02` | `snow_diff_2k.jpg`, `snow_nor_gl_2k.png`, `snow_rough_2k.png` | ×1.13 | 0.732 (spec target 0.72–0.78) |
| L1 cracked rock | `aerial_ground_rock` | `rock_diff_2k.jpg`, `rock_nor_gl_2k.png`, `rock_rough_2k.png` | ×0.52 | 0.222 (spec target 0.18–0.25) |
| L2 frozen dirt | `brown_mud_dry` | `dirt_diff_2k.jpg`, `dirt_nor_gl_2k.png`, `dirt_rough_2k.png` | ×0.62 | 0.228 |
| L3 dry grass | `withered_grass` | `grass_diff_2k.jpg`, `grass_nor_gl_2k.png`, `grass_rough_2k.png` | ×0.74 | 0.438 |

\* Selection notes: candidates were compared on 1K diffuse previews.
`snow_field_aerial` (patchy, not a clean snow layer), `dark_rock` (mean
luminance 0.113, visible tile seams) and `sparse_grass` (green, alive) were
rejected. The gain is a single linear multiplier applied to the sRGB diffuse
to land inside the spec C2 albedo bands; the gained results are committed as
`<layer>_albedo_2k.png`.

**How the layers reach the shader:** `terrain_v5.gdshader` samples
`Texture2DArray`s, but Godot 4.7 does not serialize code-created layered
textures (their layers save back as nulls — verified in game, editor and
import-plugin contexts). So `art/terrain/field_v5_pbr.tres` binds the shader,
the splat map and the scalar parameters, and `scripts/field_v5.gd` assembles
the three arrays at load time from these layer maps (albedo 2048px,
normal/rough resized to 1024px, mipmaps generated, uncompressed RGBA8 —
about 130MB of VRAM; compressing at load was rejected because BPTC encoding
of twelve layers takes minutes). Original downloads are kept next to the
processed albedos unmodified.

Prop textures in `art/props/textures/` are also Poly Haven CC0:
`bark_brown_02` (dead trees) and `dark_wood` (torii), 1K.
