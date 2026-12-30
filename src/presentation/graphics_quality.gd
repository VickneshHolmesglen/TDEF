class_name GraphicsQuality
extends RefCounted
## The player's graphics level (Settings -> Graphics), applied to the root viewport and
## the renderer's global quality switches (ADR-0049). The look itself (light, grading,
## fog, bloom) belongs to the scenery profiles and is the same at every level.
##
## 2x MSAA is left out on purpose: with it the light-shaft pass reads a broken depth
## buffer and draws bright stripes over the map (seen on 4.6.2, Vulkan, AMD). 4x is clean.

enum Level { LOW, MEDIUM, HIGH }

const DEFAULT: Level = Level.MEDIUM
## Localization keys, in Level order.
const LABELS: Array[String] = ["MAIN_MENU_GRAPHICS_LOW", "MAIN_MENU_GRAPHICS_MEDIUM", "MAIN_MENU_GRAPHICS_HIGH"]
const LOW_RENDER_SCALE: float = 0.75

## In Level order.
const SHADOW_MAP_SIZE: Array[int] = [2048, 4096, 8192]
const SHADOW_FILTER: Array[RenderingServer.ShadowQuality] = [
	RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
]
const SSAO: Array[RenderingServer.EnvironmentSSAOQuality] = [
	RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
	RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
	RenderingServer.ENV_SSAO_QUALITY_HIGH,
]


## A saved or typed-in value as a valid level.
## Example: GraphicsQuality.sanitize(9) -> Level.HIGH
static func sanitize(value: int) -> Level:
	return clampi(value, Level.LOW, Level.HIGH) as Level


## Example: GraphicsQuality.apply(GraphicsQuality.Level.HIGH, get_tree().root)
static func apply(level: Level, viewport: Viewport) -> void:
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if level == Level.LOW else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = LOW_RENDER_SCALE if level == Level.LOW else 1.0
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	viewport.msaa_3d = Viewport.MSAA_4X if level == Level.HIGH else Viewport.MSAA_DISABLED
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_16X if level == Level.HIGH else Viewport.ANISOTROPY_4X
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_MAP_SIZE[level], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[level])
	# The other arguments are the engine's own defaults (rendering/environment/ssao/*).
	RenderingServer.environment_set_ssao_quality(SSAO[level], true, 0.5, 2, 50.0, 300.0)
