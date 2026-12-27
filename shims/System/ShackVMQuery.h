#pragma once
#include <errno.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

// Godot multiplies free pages by vm.pagesize and adds xsu_avail even after a
// denied query. Use the process page size and zero guest-visible disk swap.
// Only handle read-only queries that the platform rejected for permissions.
static inline int ShackVMQueryFallback(const char *name, void *out, size_t *len, void *input, size_t inputLen) {
    if ((errno != EPERM && errno != EACCES) || !name || !len || input || inputLen) return -1;
    int page;
    struct xsw_usage swap = {0};
    const void *value;
    size_t size;
    if (!strcmp(name, "vm.pagesize")) {
        page = getpagesize();
        value = &page;
        size = sizeof(page);
    } else if (!strcmp(name, "vm.swapusage")) {
        swap.xsu_pagesize = getpagesize();
        value = &swap;
        size = sizeof(swap);
    } else return -1;
    if (out) {
        if (*len < size) {
            memcpy(out, value, *len);
            errno = ENOMEM;
            return -1;
        }
        memcpy(out, value, size);
    }
    *len = size;
    return 0;
}
