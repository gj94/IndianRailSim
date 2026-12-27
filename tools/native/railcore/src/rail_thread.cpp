#include "rail_thread.h"

#include <godot_cpp/core/class_db.hpp>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

using namespace godot;

void RailThread::_bind_methods() {
	ClassDB::bind_static_method("RailThread", D_METHOD("set_priority", "level"), &RailThread::set_priority);
	ClassDB::bind_static_method("RailThread", D_METHOD("get_priority"), &RailThread::get_priority);
}

bool RailThread::set_priority(int p_level) {
#ifdef _WIN32
	if (p_level < -2 || p_level > 2) {
		return false;
	}
	return SetThreadPriority(GetCurrentThread(), p_level) != 0;
#else
	return false;
#endif
}

int RailThread::get_priority() {
#ifdef _WIN32
	return GetThreadPriority(GetCurrentThread());
#else
	return 0;
#endif
}
