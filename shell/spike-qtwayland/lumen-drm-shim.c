/* Lumen: make Qt's framebuffers displayable on the Pixel 6a (gs101) DPU.
 *
 * Two defects in Google's exynos DPP, both measured on device 2026-10-15:
 *
 * 1. PITCH IS IGNORED. The DPP walks rows at (fb width * 4) and ignores
 *    pitches[0]. Mesa pads a 1080-wide buffer to a 4352 stride, so every row
 *    drifts 8 px and the image shears. Proven with a controlled A/B: identical
 *    pattern, pitch 4320 renders clean, pitch 4352 shears.
 *    Fix: declare the FB pitch/4 wide (1088); the plane's SRC_W still crops to
 *    1080. This is what Android's gralloc + hwcomposer do.
 *
 * 2. PIXEL BYTES ARE READ IN REVERSE. Declaring XR24 (memory [B][G][R][X]),
 *    the DPP reads [A][R][G][B], so black came out blue, red cyan, green
 *    magenta -- all five solid colours matched that rule exactly.
 *    Fix: declare the byte-reversed fourcc. BGRA8888 (BA24) is the reverse of
 *    XRGB8888/ARGB8888, and the plane advertises it. With BA24 declared and
 *    ordinary XRGB pixels, black/red/green/blue/white all render correctly.
 *
 * Preload into any KMS client (our Qt shell, phoc, ...):
 *     LD_PRELOAD=/usr/local/lib/lumen-drm-shim.so
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define FOURCC(a,b,c,d) ((uint32_t)(a) | ((uint32_t)(b) << 8) | \
                         ((uint32_t)(c) << 16) | ((uint32_t)(d) << 24))
#define FMT_XR24 FOURCC('X','R','2','4')
#define FMT_AR24 FOURCC('A','R','2','4')
#define FMT_BA24 FOURCC('B','A','2','4')
#define FMT_RA24 FOURCC('R','A','2','4')

static int quiet;
static __attribute__((constructor)) void init(void) { quiet = getenv("LUMEN_DRM_SHIM_QUIET") != NULL; }

static uint32_t fix_width(uint32_t width, const uint32_t pitches[4])
{
    if (!pitches || !pitches[0] || (pitches[0] & 3)) return width;
    uint32_t implied = pitches[0] / 4;
    return implied > width ? implied : width;
}

/* Which fourcc to declare in place of XR24/AR24. BA24 (the byte-reverse) gives
 * correct black and white but rotates the hue, so allow overriding while we
 * pin the exact channel order down: LUMEN_DRM_FMT=RA24 etc. */
static uint32_t target_fmt(void)
{
    static uint32_t cached;
    if (cached) return cached;
    const char *e = getenv("LUMEN_DRM_FMT");
    if (e && strlen(e) == 4)
        cached = FOURCC(e[0], e[1], e[2], e[3]);
    else
        cached = FMT_BA24;
    return cached;
}

static uint32_t fix_format(uint32_t fmt)
{
    switch (fmt) {
    case FMT_XR24:
    case FMT_AR24: return target_fmt();
    default:       return fmt;
    }
}

static void note(const char *fn, uint32_t w, uint32_t nw, uint32_t f, uint32_t nf)
{
    if (quiet) return;
    fprintf(stderr, "[lumen-drm-shim] %s: width %u->%u, format %.4s->%.4s\n",
            fn, w, nw, (const char *)&f, (const char *)&nf);
}

int drmModeAddFB2(int fd, uint32_t width, uint32_t height, uint32_t fmt,
                  const uint32_t handles[4], const uint32_t pitches[4],
                  const uint32_t offsets[4], uint32_t *buf_id, uint32_t flags)
{
    static int (*real)(int, uint32_t, uint32_t, uint32_t, const uint32_t[4],
                       const uint32_t[4], const uint32_t[4], uint32_t *, uint32_t);
    if (!real) real = dlsym(RTLD_NEXT, "drmModeAddFB2");
    uint32_t nw = fix_width(width, pitches), nf = fix_format(fmt);
    note("AddFB2", width, nw, fmt, nf);
    return real(fd, nw, height, nf, handles, pitches, offsets, buf_id, flags);
}

int drmModeAddFB2WithModifiers(int fd, uint32_t width, uint32_t height, uint32_t fmt,
                               const uint32_t handles[4], const uint32_t pitches[4],
                               const uint32_t offsets[4], const uint64_t modifier[4],
                               uint32_t *buf_id, uint32_t flags)
{
    static int (*real)(int, uint32_t, uint32_t, uint32_t, const uint32_t[4],
                       const uint32_t[4], const uint32_t[4], const uint64_t[4],
                       uint32_t *, uint32_t);
    if (!real) real = dlsym(RTLD_NEXT, "drmModeAddFB2WithModifiers");
    uint32_t nw = fix_width(width, pitches), nf = fix_format(fmt);
    note("AddFB2WithModifiers", width, nw, fmt, nf);
    return real(fd, nw, height, nf, handles, pitches, offsets, modifier, buf_id, flags);
}
