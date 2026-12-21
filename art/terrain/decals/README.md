# Ground-crack decal textures

Source: Poly Haven `mud_cracked_dry_riverbed_002` (CC0,
https://polyhaven.com/license), downloaded 2026-12-21 at 1K.

| File | Origin |
|---|---|
| `crack_diff_1k.jpg` | Poly Haven diffuse, unmodified |
| `crack_nor_gl_1k.jpg` | Poly Haven normal (OpenGL), unmodified |
| `crack_rough_1k.jpg` | Poly Haven roughness, unmodified (shipped for completeness; not bound — see below) |
| `crack_decal_albedo.png` | Derived by `tools/build_crack_decal.py`: RGB = source × grey-brown tint; alpha from local contrast (pixels darker than their 12px neighbourhood = crack lines), so only the crack network projects |

In-scene use (`scripts/field_v5.gd` `_build_ground_decals`): Godot `Decal`
nodes bind albedo + normal only. `Decal.texture_orm` expects channel-packed
AO/Roughness/Metalness; the standalone roughness JPG is not packed that way,
so ORM is deliberately left unbound instead of feeding a wrong-channel map.
