// Include the unedited upstream translation unit so that its existing internal
// counters can be read at process exit without changing the runtime's behavior.
#include "ShackTrapJIT.c"

__attribute__((destructor)) static void report_activity(void) {
    fprintf(stderr, "pool_bytes=%zu stores_replayed=%lu\n",
            __atomic_load_n(&next_off, __ATOMIC_RELAXED),
            __atomic_load_n(&traps, __ATOMIC_RELAXED));
}
