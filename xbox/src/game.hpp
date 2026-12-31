// The original's rules, in C, exactly as they are on the Mega Drive. See ../../megadrive/src/rules.h.

#pragma once

extern "C" {
#include "../../megadrive/src/mazes.h"
#include "../../megadrive/src/rules.h"
}

// The toolkit has a button of this name.
constexpr int LONG_PAUSE = PAUSE;
#undef PAUSE
