// clang -Wall -Wextra -Werror host/probe/test_vm_query.c -o /tmp/t && /tmp/t
#include "../../shims/System/ShackVMQuery.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    size_t len = 0;
    int page = 0;
    errno = EPERM;
    assert(!ShackVMQueryFallback("vm.pagesize", NULL, &len, NULL, 0) && len == sizeof(page));
    errno = EACCES;
    assert(!ShackVMQueryFallback("vm.pagesize", &page, &len, NULL, 0) && page == getpagesize());
    struct xsw_usage swap;
    memset(&swap, 0xff, sizeof(swap));
    len = sizeof(swap);
    errno = EPERM;
    assert(!ShackVMQueryFallback("vm.swapusage", &swap, &len, NULL, 0));
    assert(len == sizeof(swap) && !swap.xsu_total && !swap.xsu_avail && !swap.xsu_used);
    assert(swap.xsu_pagesize == (unsigned)page);
    unsigned char small[2] = {0xff, 0xff};
    len = 1;
    errno = EPERM;
    assert(ShackVMQueryFallback("vm.pagesize", small, &len, NULL, 0) == -1);
    assert(errno == ENOMEM && small[1] == 0xff);
    errno = ENOENT;
    assert(ShackVMQueryFallback("vm.pagesize", NULL, &len, NULL, 0) == -1 && errno == ENOENT);
    errno = EPERM;
    assert(ShackVMQueryFallback("vm.swapusage", NULL, &len, &page, sizeof(page)) == -1);
    assert(ShackVMQueryFallback("vm.other", NULL, &len, NULL, 0) == -1);
    assert(ShackVMQueryFallback("vm.pagesize", NULL, NULL, NULL, 0) == -1);
    assert(ShackVMQueryFallback(NULL, NULL, &len, NULL, 0) == -1);
    assert(errno == EPERM && len == 1);
    puts("VM queries ok");
}
