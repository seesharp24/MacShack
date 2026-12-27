/* Run as an x86_64 guest in native mode. AIR returns individual 4 KB pages
 * inside an arena reservation, then reserves exactly those slots with vm_map. */
#include <mach/mach.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>

enum { page = 4096, span = 16 * page };
static kern_return_t reserve(void *p, size_t n)
{
    vm_address_t addr = (vm_address_t)p;
    return vm_map(mach_task_self(), &addr, n, 0, VM_FLAGS_FIXED, MACH_PORT_NULL,
                  0, FALSE, VM_PROT_NONE, VM_PROT_ALL, VM_INHERIT_NONE);
}

#define CHECK(x) do { if (!(x)) { fprintf(stderr, "vm refill line %d: %s\n", __LINE__, #x); return 1; } } while (0)

int main(void)
{
    unsigned char *p = mmap(NULL, span, PROT_READ | PROT_WRITE,
                            MAP_PRIVATE | MAP_ANON, -1, 0);
    CHECK(p != MAP_FAILED);
    memset(p, 0x5a, span);
    /* A hole sharing a host page, a full host page and the last slot
     * immediately before the allocation's existing guard. */
    const size_t slots[] = {1, 4, 15};
    const size_t sizes[] = {1, 4, 1};
    for (unsigned i = 0; i < sizeof slots / sizeof slots[0]; ++i) {
        unsigned char *q = p + slots[i] * page;
        size_t n = sizes[i] * page;
        CHECK(vm_deallocate(mach_task_self(), (vm_address_t)q, n) == KERN_SUCCESS);
        CHECK(reserve(q, n) == KERN_SUCCESS);
        CHECK(reserve(q, n) == KERN_NO_SPACE);
        CHECK(mmap(q, n, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_FIXED,
                   -1, 0) == q);
        for (size_t j = 0; j < n; ++j) CHECK(q[j] == 0);
        memset(q, 0x5a, n);
        for (size_t j = 0; j < span; ++j) CHECK(p[j] == 0x5a);
    }
    CHECK(reserve(p + span, page) == KERN_NO_SPACE);
    CHECK(munmap(p, span) == 0);
    puts("vm refill ok");
    return 0;
}
