extends RefCounted
## Поправка вида для простого рендера OpenGL (очки Quest и старые компьютеры): свет там складывается ярче,
## а свечение (glow) дорогое. На Vulkan и DirectX ничего не меняет.

static func is_compat() -> bool:
	return RenderingServer.get_rendering_device() == null

## Без свечения и теней от солнца; brightness, saturation — чтобы картинка была как на ПК
static func adapt(env: Environment, sun: Light3D, brightness: float, saturation: float) -> void:
	if not is_compat():
		return
	env.glow_enabled = false
	env.adjustment_enabled = brightness != 1.0 or saturation != 1.0
	env.adjustment_brightness = brightness
	env.adjustment_saturation = saturation
	if sun:
		sun.shadow_enabled = false
