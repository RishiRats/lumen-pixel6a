/* Does the exynos DPP honour the framebuffer's declared pitch, or does it walk
 * rows at width*bpp? Two tests with an identical drawn pattern:
 *   A: 1080-wide dumb buffer, pitch 4320 declared  -> should be clean
 *   B: 1088-wide dumb buffer, pitch 4352 declared, FB width still 1080
 *      (exactly what Qt/Mesa hands it)             -> shears iff pitch ignored
 * Raw ioctls; no libdrm headers on this device. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

struct drm_mode_modeinfo {
    uint32_t clock;
    uint16_t hdisplay, hsync_start, hsync_end, htotal, hskew;
    uint16_t vdisplay, vsync_start, vsync_end, vtotal, vscan;
    uint32_t vrefresh, flags, type;
    char name[32];
};
struct drm_mode_crtc {
    uint64_t set_connectors_ptr;
    uint32_t count_connectors, crtc_id, fb_id, x, y, gamma_size, mode_valid;
    struct drm_mode_modeinfo mode;
};
struct drm_mode_create_dumb { uint32_t height, width, bpp, flags, handle, pitch; uint64_t size; };
struct drm_mode_map_dumb { uint32_t handle, pad; uint64_t offset; };
struct drm_mode_destroy_dumb { uint32_t handle; };
struct drm_mode_fb_cmd2 {
    uint32_t fb_id, width, height, pixel_format, flags;
    uint32_t handles[4], pitches[4], offsets[4];
    uint64_t modifier[4];
};
struct drm_mode_set_plane {
    uint32_t plane_id, crtc_id, fb_id, flags;
    int32_t crtc_x, crtc_y;
    uint32_t crtc_w, crtc_h;
    uint32_t src_x, src_y, src_h, src_w;   /* 16.16 */
};

#define DRM_IOCTL_SET_MASTER        _IO('d', 0x1e)
#define DRM_IOCTL_DROP_MASTER       _IO('d', 0x1f)
#define DRM_IOCTL_MODE_SETCRTC      _IOWR('d', 0xA2, struct drm_mode_crtc)
#define DRM_IOCTL_MODE_CREATE_DUMB  _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB     _IOWR('d', 0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_DESTROY_DUMB _IOWR('d', 0xB4, struct drm_mode_destroy_dumb)
#define DRM_IOCTL_MODE_SETPLANE     _IOWR('d', 0xB7, struct drm_mode_set_plane)
#define DRM_IOCTL_MODE_ADDFB2       _IOWR('d', 0xB8, struct drm_mode_fb_cmd2)

#define W 1080
#define H 2400
#define CRTC 163
#define CONN 190
#define PLANE 48
#define FMT 0x34325258 /* XR24 */

static void pattern(uint8_t *p, uint32_t pitch)
{
    for (uint32_t y = 0; y < H; y++) {
        uint32_t *row = (uint32_t *)(p + (size_t)y * pitch);
        for (uint32_t x = 0; x < W; x++) row[x] = 0xff202020;          /* grey */
        for (uint32_t x = 0; x < 6; x++) row[x] = 0xffffffff;          /* left edge */
        for (uint32_t x = W - 6; x < W; x++) row[x] = 0xffffffff;      /* right edge */
        if (y % 200 < 3) for (uint32_t x = 0; x < W; x++) row[x] = 0xffffffff;
        if (y < 220) for (uint32_t x = 10; x < 230; x++) row[x] = 0xffff0000;   /* red TL */
        if (y < 220) for (uint32_t x = W - 230; x < W - 10; x++) row[x] = 0xff00ff00; /* green TR */
    }
}

static int show(int fd, uint32_t bufw, uint32_t declared_pitch, const char *label)
{
    struct drm_mode_create_dumb c; memset(&c, 0, sizeof c);
    c.width = bufw; c.height = H; c.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) { printf("  %s: CREATE_DUMB: %s\n", label, strerror(errno)); return -1; }
    struct drm_mode_map_dumb m = { .handle = c.handle };
    if (ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &m) < 0) { printf("  %s: MAP_DUMB: %s\n", label, strerror(errno)); return -1; }
    uint8_t *p = mmap(NULL, c.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, m.offset);
    if (p == MAP_FAILED) { printf("  %s: mmap: %s\n", label, strerror(errno)); return -1; }
    pattern(p, c.pitch);

    struct drm_mode_fb_cmd2 f; memset(&f, 0, sizeof f);
    f.width = W; f.height = H; f.pixel_format = FMT;
    f.handles[0] = c.handle; f.pitches[0] = declared_pitch;
    if (ioctl(fd, DRM_IOCTL_MODE_ADDFB2, &f) < 0) { printf("  %s: ADDFB2(pitch=%u): %s\n", label, declared_pitch, strerror(errno)); return -1; }

    struct drm_mode_modeinfo mode = {
        .clock = 168498,
        .hdisplay = 1080, .hsync_start = 1112, .hsync_end = 1124, .htotal = 1150, .hskew = 0,
        .vdisplay = 2400, .vsync_start = 2412, .vsync_end = 2416, .vtotal = 2442, .vscan = 0,
        .vrefresh = 60, .flags = 0, .type = 0x48,
    };
    strcpy(mode.name, "1080x2400x60");
    uint32_t conn = CONN;
    struct drm_mode_crtc sc; memset(&sc, 0, sizeof sc);
    sc.crtc_id = CRTC; sc.fb_id = f.fb_id; sc.mode = mode; sc.mode_valid = 1;
    sc.set_connectors_ptr = (uint64_t)(uintptr_t)&conn; sc.count_connectors = 1;
    if (ioctl(fd, DRM_IOCTL_MODE_SETCRTC, &sc) < 0) printf("  %s: SETCRTC: %s\n", label, strerror(errno));

    struct drm_mode_set_plane sp; memset(&sp, 0, sizeof sp);
    sp.plane_id = PLANE; sp.crtc_id = CRTC; sp.fb_id = f.fb_id;
    sp.crtc_w = W; sp.crtc_h = H;
    sp.src_w = W << 16; sp.src_h = H << 16;
    if (ioctl(fd, DRM_IOCTL_MODE_SETPLANE, &sp) < 0) printf("  %s: SETPLANE: %s\n", label, strerror(errno));

    printf("  %s: buffer %ux%u real pitch=%u, FB declares width=%u pitch=%u -> on screen now\n",
           label, bufw, H, c.pitch, W, declared_pitch);
    fflush(stdout);
    return (int)c.handle;
}

int main(int argc, char **argv)
{
    int secs = argc > 1 ? atoi(argv[1]) : 15;
    const char *which = argc > 2 ? argv[2] : "AB";
    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) { printf("open: %s\n", strerror(errno)); return 1; }
    if (ioctl(fd, DRM_IOCTL_SET_MASTER, 0) < 0) printf("SET_MASTER: %s\n", strerror(errno));

    if (strchr(which, 'A')) {
        printf("TEST A: correct pitch (4320) -- expect a CLEAN pattern\n");
        show(fd, 1080, 4320, "A");
        sleep(secs);
    }
    if (strchr(which, 'B')) {
        printf("TEST B: Qt's situation -- 1088-wide buffer, pitch 4352, FB width 1080\n");
        show(fd, 1088, 4352, "B");
        sleep(secs);
    }

    ioctl(fd, DRM_IOCTL_DROP_MASTER, 0);
    close(fd);
    return 0;
}
