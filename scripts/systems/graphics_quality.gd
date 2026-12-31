class_name GraphicsQuality
extends RefCounted
## Renderer-wide settings per quality level. Map-specific ones (grass, shadow
## distance, tree detail) are set by the environment itself.
##
## Levels run from -1 (very low) to 3 (ultra). Very low was added later, and
## counting from -1 keeps the levels in existing settings files valid.

const VERY_LOW := -1


## values: one entry per level, starting with very low. Never index an array with
## the level itself: -1 would be its last entry.
static func pick(values: Array, level: int) -> Variant:
	return values[clampi(level - VERY_LOW, 0, values.size() - 1)]


static func apply(viewport: Viewport, level: int) -> void:
	# Plain bilinear scaling: FSR cost more than the pixels it saved.
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = pick([0.5, 0.67, 1.0, 1.0, 1.0], level)
	viewport.msaa_3d = pick([Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED,
		Viewport.MSAA_2X, Viewport.MSAA_4X], level)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level < 2 \
		else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_2X if level == VERY_LOW else Viewport.ANISOTROPY_8X
	# Imported models switch to their simpler versions sooner.
	viewport.mesh_lod_threshold = 2.0 if level == VERY_LOW else 1.0
	RenderingServer.directional_shadow_atlas_set_size(pick([1024, 1024, 2048, 4096, 8192], level), true)
