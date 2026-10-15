/* Show the four "all three channels differ" colours that break, cycling the
 * DECLARED fourcc across all eight 32bpp orderings the plane advertises.
 * Pixels are always ordinary XRGB8888 (what Qt writes). One run, one answer:
 * whichever step shows blue / orange / yellow-green / spring-green is correct. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

struct drm_mode_modeinfo { uint32_t clock; uint16_t hdisplay, hsync_start, hsync_end, htotal, hskew,
    vdisplay, vsync_start, vsync_end, vtotal, vscan; uint32_t vrefresh, flags, type; char name[32]; };
struct drm_mode_crtc { uint64_t set_connectors_ptr; uint32_t count_connectors, crtc_id, fb_id, x, y,
    gamma_size, mode_valid; struct drm_mode_modeinfo mode; };
struct drm_mode_create_dumb { uint32_t height, width, bpp, flags, handle, pitch; uint64_t size; };
struct drm_mode_map_dumb { uint32_t handle, pad; uint64_t offset; };
struct drm_mode_fb_cmd2 { uint32_t fb_id, width, height, pixel_format, flags;
    uint32_t handles[4], pitches[4], offsets[4]; uint64_t modifier[4]; };
struct drm_mode_set_plane { uint32_t plane_id, crtc_id, fb_id, flags; int32_t crtc_x, crtc_y;
    uint32_t crtc_w, crtc_h, src_x, src_y, src_h, src_w; };
struct drm_mode_fb_cmd { uint32_t fb_id, width, height, pitch, bpp, depth, handle; };
#define DRM_IOCTL_SET_MASTER       _IO('d', 0x1e)
#define DRM_IOCTL_MODE_SETCRTC     _IOWR('d', 0xA2, struct drm_mode_crtc)
#define DRM_IOCTL_MODE_RMFB        _IOWR('d', 0xAF, unsigned int)
#define DRM_IOCTL_MODE_CREATE_DUMB _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB    _IOWR('d', 0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_SETPLANE    _IOWR('d', 0xB7, struct drm_mode_set_plane)
#define DRM_IOCTL_MODE_ADDFB2      _IOWR('d', 0xB8, struct drm_mode_fb_cmd2)
#define BUFW 1088
#define W 1080
#define H 2400
#define CRTC 163
#define CONN 190
#define PLANE 48

int main(int argc, char **argv)
{
    int secs = argc > 1 ? atoi(argv[1]) : 9;
    static const char *fmts[] = { "XR24","AR24","XB24","AB24","RA24","RX24","BA24","BX24" };
    /* the four colours that go wrong; all three channels differ in each */
    static const struct { uint8_t r,g,b; const char *want; } col[4] = {
        { 0x00,0x50,0xef, "BLUE"         },
        { 0xef,0x50,0x00, "ORANGE"       },
        { 0x50,0xef,0x00, "YELLOW-GREEN" },
        { 0x00,0xef,0x50, "SPRING-GREEN" },
    };
    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) { printf("open: %s\n", strerror(errno)); return 1; }
    ioctl(fd, DRM_IOCTL_SET_MASTER, 0);
    struct drm_mode_create_dumb c; memset(&c, 0, sizeof c);
    c.width = BUFW; c.height = H; c.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) { printf("dumb: %s\n", strerror(errno)); return 1; }
    struct drm_mode_map_dumb m = { .handle = c.handle };
    ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &m);
    uint8_t *p = mmap(NULL, c.size, PROT_READ|PROT_WRITE, MAP_SHARED, fd, m.offset);
    if (p == MAP_FAILED) { printf("mmap: %s\n", strerror(errno)); return 1; }
    /* four horizontal bands, ordinary XRGB8888 */
    for (uint32_t y = 0; y < H; y++) {
        uint32_t *row = (uint32_t *)(p + (size_t)y * c.pitch);
        unsigned i = y / (H / 4); if (i > 3) i = 3;
        uint32_t v = 0xff000000u | ((uint32_t)col[i].r << 16) | ((uint32_t)col[i].g << 8) | col[i].b;
        for (uint32_t x = 0; x < W; x++) row[x] = v;
    }
    struct drm_mode_modeinfo mode = { .clock=168498, .hdisplay=1080, .hsync_start=1112,
        .hsync_end=1124, .htotal=1150, .vdisplay=2400, .vsync_start=2412, .vsync_end=2416,
        .vtotal=2442, .vrefresh=60, .flags=0, .type=0x48 };
    strcpy(mode.name, "1080x2400x60");

    printf("bands top->bottom should be: BLUE / ORANGE / YELLOW-GREEN / SPRING-GREEN\n");
    for (unsigned k = 0; k < sizeof fmts / sizeof fmts[0]; k++) {
        const char *f = fmts[k];
        uint32_t fourcc = (uint32_t)f[0] | ((uint32_t)f[1]<<8) | ((uint32_t)f[2]<<16) | ((uint32_t)f[3]<<24);
        struct drm_mode_fb_cmd2 fb; memset(&fb, 0, sizeof fb);
        fb.width = BUFW; fb.height = H; fb.pixel_format = fourcc;
        fb.handles[0] = c.handle; fb.pitches[0] = c.pitch;
        if (ioctl(fd, DRM_IOCTL_MODE_ADDFB2, &fb) < 0) {
            printf("  step %u: %s -- rejected (%s)\n", k + 1, f, strerror(errno));
            continue;
        }
        uint32_t conn = CONN;
        struct drm_mode_crtc sc; memset(&sc, 0, sizeof sc);
        sc.crtc_id = CRTC; sc.fb_id = fb.fb_id; sc.mode = mode; sc.mode_valid = 1;
        sc.set_connectors_ptr = (uint64_t)(uintptr_t)&conn; sc.count_connectors = 1;
        ioctl(fd, DRM_IOCTL_MODE_SETCRTC, &sc);
        struct drm_mode_set_plane sp; memset(&sp, 0, sizeof sp);
        sp.plane_id = PLANE; sp.crtc_id = CRTC; sp.fb_id = fb.fb_id;
        sp.crtc_w = W; sp.crtc_h = H; sp.src_w = W << 16; sp.src_h = H << 16;
        ioctl(fd, DRM_IOCTL_MODE_SETPLANE, &sp);
        printf("  step %u of 8: declared %s\n", k + 1, f);
        fflush(stdout);
        sleep(secs);
        ioctl(fd, DRM_IOCTL_MODE_RMFB, &fb.fb_id);
    }
    printf("sweep done\n");
    return 0;
}
