// SPDX-License-Identifier: GPL-2.0-or-later
#include "HengeEMProxy.h"
#include <assert.h>
static int mode,starts,exits,releases;
void test_mode(int n) { mode=n; }
void test_counts(int a,int b,int c) { assert(starts==a && exits==b && releases==c); }
HengeEMProxySession henge_emproxy_begin(void) {
    starts++;
    switch(mode) {
    case 1: return (HengeEMProxySession){true,true,"internal ready"};
    case 2: return (HengeEMProxySession){false,true,"external ready"};
    case 3: return (HengeEMProxySession){false,true,"other route; original helper"};
    case 4: return (HengeEMProxySession){true,false,"no reply through WireGuard"};
    case 5: return (HengeEMProxySession){false,false,"port occupied"};
    default: __builtin_trap();
    }
}
void henge_emproxy_end(HengeEMProxySession session) { exits++; if (session.owned) releases++; }
