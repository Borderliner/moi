#include "moi_plugin.h"

typedef struct { int (*add)(int, int); } Arithmetic;
static int add(int a, int b) { return a + b; }
static const Arithmetic functions = { add };
static const MoiProvider tables[] = { MOI_PROVIDER("test.arithmetic", 2, functions) };
const MoiPluginV2 moi_numbers_plugin = { .providers = tables, .provider_count = SDL_arraysize(tables) };
