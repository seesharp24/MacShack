#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#define PROBE(type,suffix,reg) \
__attribute__((noinline)) static type probe_##suffix(unsigned char *addr, type src) { \
    type out; \
    __asm__ volatile("mov" #suffix " %" #reg "1, (%2)\n\tmov" #suffix " (%2), %" #reg "0" \
                     : "=r"(out) : "r"(src),"r"(addr) : "memory"); \
    return out; \
}
PROBE(uint64_t,q,q)
PROBE(uint32_t,l,k)
PROBE(uint16_t,w,w)
#define CHECK(type,suffix) do { \
    memset(block,0x55,64); memset(want,0x55,64); \
    type src=(type)(0x1122334455667788ULL+offset+pass); \
    memcpy(want+offset,&src,sizeof(src)); \
    if(probe_##suffix(block+offset,src)!=src || memcmp(block,want,64)) return 2; \
    ++count; \
} while(0)
int main(void) {
    unsigned char *block=malloc(64),want[64];
    int count=0;
    if (!block) return 3;
    for (int pass=0;pass<4;pass++) for (int i=0;i<16;i++) {
        int offset=16+((i+4)&15);
        CHECK(uint64_t,q); CHECK(uint32_t,l); CHECK(uint16_t,w);
    }
    printf("%d unaligned and aligned guest round trips passed\n",count);
    free(block);
    return 0;
}
