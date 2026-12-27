#pragma once

#include <godot_cpp/classes/ref_counted.hpp>

namespace godot {

// The calling thread's place in the queue for a processor (game/frame_threads.gd).
// Godot's own Thread priority does nothing on Windows. No railway state here.
class RailThread : public RefCounted {
	GDCLASS(RailThread, RefCounted);

protected:
	static void _bind_methods();

public:
	// Windows' levels: -2 lowest to 2 highest. True when it was set.
	static bool set_priority(int p_level);
	static int get_priority();
};

} // namespace godot
