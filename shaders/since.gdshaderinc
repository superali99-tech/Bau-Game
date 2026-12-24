// Vergangene Zeit seit t0. Die OpenGL-Ausweichdarstellung speichert Instanzdaten nur halbgenau;
// dort laufen Startzeiten alle 256 s um (siehe Inst.stamp).
float since(float now, float t0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mod(now - t0 + 8.0, 256.0) - 8.0;
#else
	return now - t0;
#endif
}
