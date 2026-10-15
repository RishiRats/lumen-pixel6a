/* Diagnostic shim: read the actual bytes Qt writes into its scanout buffer.
 * The DPU renders our blue (#0050ef) tiles green and photo-based guessing has
 * not pinned the channel order down, so measure instead of looking.
 * On AddFB2 we PRIME-export the GEM handle and mmap it; after enough atomic
 * commits (UI painted) we print raw bytes from a few screen positions.
 * Also applies the known-good width fix and the format override. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

struct drm_prime_handle { uint32_t handle, flags; int32_t fd; };
#define DRM_IOCTL_PRIME_HANDLE_TO_FD _IOWR('d', 0x2d, struct drm_prime_handle)

#define FOURCC(a,b,c,d) ((uint32_t)(a)|((uint32_t)(b)<<8)|((uint32_t)(c)<<16)|((uint32_t)(d)<<24))
#define FMT_XR24 FOURCC('X','R','2','4')
#define FMT_AR24 FOURCC('A','R','2','4')

static struct { const uint8_t *map; size_t len; uint32_t pitch, w, h; } bufs[8];
static int nbufs, commits, dumped;

static uint32_t target_fmt(void)
{
    const char *e = getenv("LUMEN_DRM_FMT");
    if (e && strlen(e) == 4) return FOURCC(e[0], e[1], e[2], e[3]);
    return FOURCC('B','A','2','4');
}

static void grab(int fd, uint32_t handle, uint32_t w, uint32_t h, uint32_t pitch)
{
    if (nbufs >= 8) return;
    struct drm_prime_handle p;
    memset(&p, 0, sizeof p);
    p.handle = handle;
    if (ioctl(fd, DRM_IOCTL_PRIME_HANDLE_TO_FD, &p) < 0) {
        fprintf(stderr, "[dump] PRIME export failed: %s\n", strerror(errno));
        return;
    }
    size_t len = (size_t)pitch * h;
    void *m = mmap(NULL, len, PROT_READ, MAP_SHARED, p.fd, 0);
    close(p.fd);
    if (m == MAP_FAILED) { fprintf(stderr, "[dump] mmap failed: %s\n", strerror(errno)); return; }
    bufs[nbufs].map = m; bufs[nbufs].len = len; bufs[nbufs].pitch = pitch;
    bufs[nbufs].w = w; bufs[nbufs].h = h;
    fprintf(stderr, "[dump] mapped buffer %d: %ux%u pitch %u\n", nbufs, w, h, pitch);
    nbufs++;
}

static void dump_pixels(void)
{
    static const struct { uint32_t x, y; const char *what; } pts[] = {
        { 540,  400, "inside the big top tile (expect #0050ef)" },
        { 300,  900, "second-row tile" },
        { 540, 2300, "below the tiles (expect black)" },
        {  60,  120, "'start' text area (expect white-ish)" },
    };
    for (int b = 0; b < nbufs; b++) {
        for (unsigned i = 0; i < sizeof pts / sizeof pts[0]; i++) {
            if (pts[i].x >= bufs[b].w || pts[i].y >= bufs[b].h) continue;
            const uint8_t *px = bufs[b].map + (size_t)pts[i].y * bufs[b].pitch + (size_t)pts[i].x * 4;
            fprintf(stderr, "[dump] buf%d (%4u,%4u) bytes b0=%02x b1=%02x b2=%02x b3=%02x  %s\n",
                    b, pts[i].x, pts[i].y, px[0], px[1], px[2], px[3], pts[i].what);
        }
    }
    fflush(stderr);
}

int drmModeAddFB2(int fd, uint32_t width, uint32_t height, uint32_t fmt,
                  const uint32_t handles[4], const uint32_t pitches[4],
                  const uint32_t offsets[4], uint32_t *buf_id, uint32_t flags)
{
    static int (*real)(int, uint32_t, uint32_t, uint32_t, const uint32_t[4],
                       const uint32_t[4], const uint32_t[4], uint32_t *, uint32_t);
    if (!real) real = dlsym(RTLD_NEXT, "drmModeAddFB2");
    uint32_t nw = width, nf = fmt;
    if (pitches && pitches[0] && !(pitches[0] & 3) && pitches[0] / 4 > width) nw = pitches[0] / 4;
    if (fmt == FMT_XR24 || fmt == FMT_AR24) nf = target_fmt();
    if (handles && handles[0] && pitches) grab(fd, handles[0], nw, height, pitches[0]);
    return real(fd, nw, height, nf, handles, pitches, offsets, buf_id, flags);
}

int drmModeAtomicCommit(int fd, void *req, uint32_t flags, void *user_data)
{
    static int (*real)(int, void *, uint32_t, void *);
    if (!real) real = dlsym(RTLD_NEXT, "drmModeAtomicCommit");
    if (!dumped && ++commits == 40) { dumped = 1; dump_pixels(); }
    return real(fd, req, flags, user_data);
}
