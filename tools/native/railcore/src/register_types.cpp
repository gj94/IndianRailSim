#include <gdextension_interface.h>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

#include "rail_core.h"
#include "rail_forecast.h"
#include "rail_ground.h"
#include "rail_thread.h"
#include "rail_track.h"

using namespace godot;

void initialize_railcore(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(RailCore);
	GDREGISTER_CLASS(RailTrack);
	GDREGISTER_CLASS(RailForecast);
	GDREGISTER_CLASS(RailGround);
	GDREGISTER_CLASS(RailClear);
	GDREGISTER_CLASS(RailTracks);
	GDREGISTER_CLASS(RailThread);
}

void uninitialize_railcore(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT railcore_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	::godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_railcore);
	init_obj.register_terminator(uninitialize_railcore);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
