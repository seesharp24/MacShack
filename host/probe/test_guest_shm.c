// clang -Wall -Wextra -Werror host/probe/test_guest_shm.c host/ShackGuestShm.c -o /tmp/test-shm && /tmp/test-shm
// Also compile this file alone for x86_64 with -DSHACK_X86_GUEST to test the native bridge in a host that
// registers ShackGuestShmSymbol. Do not run that binary outside the test host.
#include <assert.h>
#include <errno.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/shm.h>

#ifndef SHACK_X86_GUEST
extern void *ShackGuestShmSymbol(const char *name);
#define shmget ((int (*)(key_t, size_t, int))ShackGuestShmSymbol("shmget"))
#define shmat ((void *(*)(int, const void *, int))ShackGuestShmSymbol("shmat"))
#define shmdt ((int (*)(const void *))ShackGuestShmSymbol("shmdt"))
#define shmctl ((int (*)(int, int, struct shmid_ds *))ShackGuestShmSymbol("shmctl"))
#endif

enum { kKey = 0x3924732, kBytes = 0xfc10 };
static void *alias(void *p) {
    int id = *(int *)p;
    assert(shmget(kKey, 0, 0) == id);
    char *b = shmat(id, NULL, 0);
    assert(b != (void *)-1 && !strcmp(b, "same pages") && b[kBytes-1] == 42);
    b[kBytes-1] = 17;
    assert(!shmdt(b));
    return NULL;
}

int main(void) {
#ifndef SHACK_X86_GUEST
    assert(!ShackGuestShmSymbol("shm_open") && !ShackGuestShmSymbol("sem_open") && !ShackGuestShmSymbol("shm_unlink"));
#endif
    assert(shmget(kKey, kBytes, 0) == -1 && errno == ENOENT);
    assert(shmget(kKey, 0, IPC_CREAT | 0600) == -1 && errno == EINVAL);
    int id = shmget(kKey, kBytes, IPC_CREAT | 0600);
    assert(id > 0 && shmget(kKey, kBytes, IPC_CREAT | 0600) == id);
    assert(shmget(kKey, kBytes, IPC_CREAT | IPC_EXCL | 0600) == -1 && errno == EEXIST);
    assert(shmget(kKey, kBytes+1, 0600) == -1 && errno == EINVAL);
    char *a = shmat(id, NULL, 0600);   // AIR also passes the creation mode to shmat
    assert(a != (void *)-1 && a[0] == 0 && a[kBytes-1] == 0);
    strcpy(a, "same pages");
    a[kBytes-1] = 42;
    pthread_t thread;
    assert(!pthread_create(&thread, NULL, alias, &id));
    assert(!pthread_join(thread, NULL));
    assert(a[kBytes-1] == 17);
    const char *r = shmat(id, NULL, SHM_RDONLY | 0600);
    assert(r != (void *)-1 && r != a && r[kBytes-1] == 17);
    struct shmid_ds ds;
    assert(!shmctl(id, IPC_STAT, &ds) && ds.shm_segsz == kBytes && ds.shm_nattch == 2);
    assert(ds.shm_perm._key == kKey && ds.shm_perm.mode == 0600);
    ds.shm_perm.mode = 0640;
    assert(!shmctl(id, IPC_SET, &ds));
    assert(!shmctl(id, IPC_STAT, &ds) && ds.shm_perm.mode == 0640);
    assert(!shmctl(id, IPC_RMID, NULL));
    assert(shmget(kKey, 0, 0) == -1 && errno == ENOENT);
    assert(shmat(id, NULL, 0) == (void *)-1 && errno == EINVAL);
    int fresh = shmget(kKey, kBytes, IPC_CREAT | IPC_EXCL | 0600);
    assert(fresh > 0 && fresh != id);
    char *b = shmat(fresh, NULL, 0);
    assert(b != (void *)-1 && b[0] == 0);
    a[0] = 'Z';
    assert(r[0] == 'Z' && b[0] == 0);
    assert(!shmdt(a) && !shmdt(r));
    assert(shmdt(a) == -1 && errno == EINVAL);
    assert(!shmdt(b) && !shmctl(fresh, IPC_RMID, NULL));
    int x = shmget(IPC_PRIVATE, 1, 0600), y = shmget(IPC_PRIVATE, 1, 0600);
    assert(x > 0 && y > 0 && x != y);
    assert(!shmctl(x, IPC_RMID, NULL) && !shmctl(y, IPC_RMID, NULL));
    puts("System V shared memory passed, including cross-thread aliasing and deferred removal");
}
