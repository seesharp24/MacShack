// Intel games import the four System V shared-memory functions through AArchX.
// iOS raises SIGSYS on shmget. Keep keys private to this process and back each
// segment with a separate unlinked temporary file so attachments alias the same
// pages. The kernel reclaims files and mappings even on an abrupt game exit.
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/shm.h>
#include <time.h>
#include <unistd.h>

typedef struct Segment {
    int id, fd, removed;
    struct shmid_ds info;
    struct Segment *next;
} Segment;

typedef struct Attachment {
    void *addr;
    Segment *segment;
    struct Attachment *next;
} Attachment;

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static Segment *segments;
static Attachment *attachments;
static int nextID = 1;

static Segment *findSegment(int id) {
    for (Segment *s = segments; s; s = s->next)
        if (s->id == id) return s;
    return NULL;
}

static void reap(Segment *s) {
    if (!s->removed || s->info.shm_nattch) return;
    Segment **p = &segments;
    while (*p != s) p = &(*p)->next;
    *p = s->next;
    close(s->fd);
    free(s);
}

static int segmentFile(size_t size) {
    const char *tmp = getenv("TMPDIR");   // set by ShackGameLaunch to Play's private temporary directory
    char path[PATH_MAX];
    if (!tmp || !*tmp) { errno = ENOENT; return -1; }
    if (snprintf(path, sizeof path, "%s/shack-shm-XXXXXX", tmp) >= (int)sizeof path) {
        errno = ENAMETOOLONG;
        return -1;
    }
    int fd = mkstemp(path);
    if (fd < 0) return -1;
    if (unlink(path) || fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 || ftruncate(fd, (off_t)size)) {
        int error = errno;
        close(fd);
        errno = error;
        return -1;
    }
    return fd;
}

static int guestShmget(key_t key, size_t size, int flags) {
    pthread_mutex_lock(&lock);
    Segment *s = NULL;
    int error = 0;
    if (key != IPC_PRIVATE)
        for (s = segments; s; s = s->next)
            if (!s->removed && s->info.shm_perm._key == key) break;
    if (s) {
        if ((flags & IPC_CREAT) && (flags & IPC_EXCL)) error = EEXIST;
        else if (size > s->info.shm_segsz) error = EINVAL;
    } else if (key != IPC_PRIVATE && !(flags & IPC_CREAT)) error = ENOENT;
    else if (!size || size > INT64_MAX) error = EINVAL;
    else if (!(s = calloc(1, sizeof *s))) error = ENOMEM;
    else if ((s->fd = segmentFile(size)) < 0) {
        error = errno;
        free(s);
    } else {
        while (findSegment(nextID)) nextID = nextID == INT_MAX ? 1 : nextID + 1;
        s->id = nextID;
        nextID = nextID == INT_MAX ? 1 : nextID + 1;
        s->info.shm_segsz = size;
        s->info.shm_perm.uid = s->info.shm_perm.cuid = getuid();
        s->info.shm_perm.gid = s->info.shm_perm.cgid = getgid();
        s->info.shm_perm.mode = flags & 0777;
        s->info.shm_perm._key = key;
        s->info.shm_cpid = getpid();
        s->info.shm_ctime = time(NULL);
        s->next = segments;
        segments = s;
        if (s->id <= 4) fprintf(stderr, "[MacShack] Intel shared memory: created local segment %d (%zu bytes)\n", s->id, size);
    }
    int id = error ? -1 : s->id;
    pthread_mutex_unlock(&lock);
    if (error) errno = error;
    return id;
}

static void *guestShmat(int id, const void *requested, int flags) {
    pthread_mutex_lock(&lock);
    Segment *s = findSegment(id);
    Attachment *a = NULL;
    int error = 0;
    void *result = MAP_FAILED;
    // AIR passes its creation mode (0600) to shmat too. These low permission
    // bits do not select the mapping protection. SHM_RDONLY still does.
    if (!s || s->removed || (flags & ~(SHM_RDONLY | SHM_RND | 0777))) error = EINVAL;
    else if (s->info.shm_nattch == USHRT_MAX) error = EMFILE;
    else if (!(a = malloc(sizeof *a))) error = ENOMEM;
    else {
        uintptr_t addr = (uintptr_t)requested;
        if (flags & SHM_RND) addr &= ~(uintptr_t)4095;   // x86_64 guest boundary
        int prot = PROT_READ | ((flags & SHM_RDONLY) ? 0 : PROT_WRITE);
        // Never overwrite an existing mapping to satisfy an explicit address.
        result = mmap((void *)addr, s->info.shm_segsz, prot, MAP_SHARED, s->fd, 0);
        if (result == MAP_FAILED) error = errno;
        else if (requested && result != (void *)addr) {
            munmap(result, s->info.shm_segsz);
            error = EINVAL;
        }
        if (error) free(a);
        else {
            *a = (Attachment){result, s, attachments};
            attachments = a;
            s->info.shm_nattch++;
            s->info.shm_lpid = getpid();
            s->info.shm_atime = time(NULL);
        }
    }
    pthread_mutex_unlock(&lock);
    if (error) { errno = error; return MAP_FAILED; }
    return result;
}

static int guestShmdt(const void *addr) {
    pthread_mutex_lock(&lock);
    Attachment **p = &attachments;
    while (*p && (*p)->addr != addr) p = &(*p)->next;
    Attachment *a = *p;
    int error = 0;
    if (!a) error = EINVAL;
    else if (munmap(a->addr, a->segment->info.shm_segsz)) error = errno;
    else {
        Segment *s = a->segment;
        *p = a->next;
        free(a);
        s->info.shm_nattch--;
        s->info.shm_lpid = getpid();
        s->info.shm_dtime = time(NULL);
        reap(s);
    }
    pthread_mutex_unlock(&lock);
    if (error) { errno = error; return -1; }
    return 0;
}

static int guestShmctl(int id, int cmd, struct shmid_ds *ds) {
    pthread_mutex_lock(&lock);
    Segment *s = findSegment(id);
    int error = 0;
    if (!s || s->removed) error = EINVAL;
    else if (cmd == IPC_RMID) {
        s->removed = 1;   // the key is immediately reusable, existing attachments stay live
        reap(s);
    } else if ((cmd == IPC_STAT || cmd == IPC_SET) && !ds) error = EFAULT;
    else if (cmd == IPC_STAT) *ds = s->info;
    else if (cmd == IPC_SET) {
        s->info.shm_perm.mode = ds->shm_perm.mode & 0777;
        s->info.shm_ctime = time(NULL);
    } else error = EINVAL;
    pthread_mutex_unlock(&lock);
    if (error) { errno = error; return -1; }
    return 0;
}

// AArchX's native bridge uses the C names. Leave POSIX shm_open and all
// unrelated imports to the usual host and Steam handlers.
void *ShackGuestShmSymbol(const char *name) {
    if (!strcmp(name, "shmget")) return guestShmget;
    if (!strcmp(name, "shmat")) return guestShmat;
    if (!strcmp(name, "shmdt")) return guestShmdt;
    if (!strcmp(name, "shmctl")) return guestShmctl;
    return NULL;
}
