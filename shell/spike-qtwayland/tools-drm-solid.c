/* Show solid full-screen colours in a chosen DRM format, one at a time, so the
 * colour seen is unambiguous. Re-commits the plane after each repaint because
 * this panel is command-mode (hw trigger): changing memory alone sends nothing.
 * Buffer is 1088 wide so pitch == width*4 (the DPP ignores the declared pitch). */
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
    uint32_t vrefresh, flags, type; char name[32];
};
struct drm_mode_crtc {
    uint64_t set_connectors_ptr;
    uint32_t count_connectors, crtc_id, fb_id, x, y, gamma_size, mode_valid;
    struct drm_mode_modeinfo mode;
};
struct drm_mode_create_dumb { uint32_t height, width, bpp, flags, handle, pitch; uint64_t size; };
struct drm_mode_map_dumb { uint32_t handle, pad; uint64_t offset; };
struct drm_mode_fb_cmd2 {
    uint32_t fb_id, width, height, pixel_format, flags;
    uint32_t handles[4], pitches[4], offsets[4]; uint64_t modifier[4];
};
struct drm_mode_set_plane {
    uint32_t plane_id, crtc_id, fb_id, flags;
    int32_t crtc_x, crtc_y; uint32_t crtc_w, crtc_h;
    uint32_t src_x, src_y, src_h, src_w;
};
#define DRM_IOCTL_SET_MASTER       _IO('d', 0x1e)
#define DRM_IOCTL_DROP_MASTER      _IO('d', 0x1f)
#define DRM_IOCTL_MODE_SETCRTC     _IOWR('d', 0xA2, struct drm_mode_crtc)
#define DRM_IOCTL_MODE_CREATE_DUMB _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB    _IOWR('d', 0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_SETPLANE    _IOWR('d', 0xB7, struct drm_mode_set_plane)
#define DRM_IOCTL_MODE_ADDFB2      _IOWR('d', 0xB8, struct drm_mode_fb_cmd2)
/* Android dataspace properties on the plane. Nothing in a bare KMS path sets
 * these, so they sit at "Unspecified" and the DPU applies some default colour
 * conversion; Android's composer HAL always sets BT709 / sRGB / Full. */
struct drm_mode_obj_set_property { uint64_t value; uint32_t prop_id, obj_id, obj_type; };
#define DRM_IOCTL_MODE_OBJ_SETPROPERTY _IOWR('d', 0xBA, struct drm_mode_obj_set_property)
#define DRM_MODE_OBJECT_PLANE 0xeeeeeeee
static void set_prop(int fd, uint32_t plane, uint32_t prop, uint64_t val, const char *name)
{
    struct drm_mode_obj_set_property sp = { .value = val, .prop_id = prop,
                                            .obj_id = plane, .obj_type = DRM_MODE_OBJECT_PLANE };
    if (ioctl(fd, DRM_IOCTL_MODE_OBJ_SETPROPERTY, &sp) < 0)
        printf("  set %s=%llu failed: %s\n", name, (unsigned long long)val, strerror(errno));
    else
        printf("  set %s=%llu ok\n", name, (unsigned long long)val);
}
#define BUFW 1088
#define W 1080
#define H 2400
#define CRTC 163
#define CONN 190
#define PLANE 48

static uint32_t pack(const char *f, uint8_t r, uint8_t g, uint8_t b, int opaque)
{
    uint32_t a8 = opaque ? 0xff000000u : 0u;
    uint32_t a2 = opaque ? (3u << 30) : 0u;
    if (!strcmp(f, "XR24") || !strcmp(f, "AR24"))
        return a8 | ((uint32_t)r << 16) | ((uint32_t)g << 8) | b;
    if (!strcmp(f, "XB24") || !strcmp(f, "AB24"))
        return a8 | ((uint32_t)b << 16) | ((uint32_t)g << 8) | r;
    if (!strcmp(f, "AB30"))
        return a2 | (((uint32_t)b << 2) << 20) | (((uint32_t)g << 2) << 10) | ((uint32_t)r << 2);
    if (!strcmp(f, "SWAP")) {
        /* memory bytes b0=A, b1=R, b2=G, b3=B -- the order this DPP actually
         * reads (derived from five solid-colour frames). */
        return ((uint32_t)b << 24) | ((uint32_t)g << 16) | ((uint32_t)r << 8) | (opaque ? 0xffu : 0u);
    }
    if (!strcmp(f, "AR30"))
        return a2 | (((uint32_t)r << 2) << 20) | (((uint32_t)g << 2) << 10) | ((uint32_t)b << 2);
    return 0;
}
static uint32_t fourcc(const char *f)
{ return (uint32_t)f[0] | ((uint32_t)f[1] << 8) | ((uint32_t)f[2] << 16) | ((uint32_t)f[3] << 24); }

int main(int argc, char **argv)
{
    const char *f = argc > 1 ? argv[1] : "XR24";      /* format DECLARED to DRM */
    int secs = argc > 2 ? atoi(argv[2]) : 6;
    int opaque = argc > 3 ? atoi(argv[3]) : 1;   /* 0 = leave alpha/X bits zero */
    const char *pf = argc > 4 ? argv[4] : f;     /* format the PIXELS are packed in */

    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) { printf("open: %s\n", strerror(errno)); return 1; }
    ioctl(fd, DRM_IOCTL_SET_MASTER, 0);

    struct drm_mode_create_dumb c; memset(&c, 0, sizeof c);
    c.width = BUFW; c.height = H; c.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) { printf("CREATE_DUMB: %s\n", strerror(errno)); return 1; }
    struct drm_mode_map_dumb m = { .handle = c.handle };
    ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &m);
    uint8_t *p = mmap(NULL, c.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, m.offset);
    if (p == MAP_FAILED) { printf("mmap: %s\n", strerror(errno)); return 1; }

    struct drm_mode_fb_cmd2 fb; memset(&fb, 0, sizeof fb);
    fb.width = BUFW; fb.height = H; fb.pixel_format = fourcc(f);
    fb.handles[0] = c.handle; fb.pitches[0] = c.pitch;
    if (ioctl(fd, DRM_IOCTL_MODE_ADDFB2, &fb) < 0) { printf("ADDFB2 %s: %s\n", f, strerror(errno)); return 1; }

    struct drm_mode_modeinfo mode = {
        .clock = 168498, .hdisplay = 1080, .hsync_start = 1112, .hsync_end = 1124,
        .htotal = 1150, .vdisplay = 2400, .vsync_start = 2412, .vsync_end = 2416,
        .vtotal = 2442, .vrefresh = 60, .flags = 0, .type = 0x48,
    };
    strcpy(mode.name, "1080x2400x60");
    uint32_t conn = CONN;
    struct drm_mode_crtc sc; memset(&sc, 0, sizeof sc);
    sc.crtc_id = CRTC; sc.fb_id = fb.fb_id; sc.mode = mode; sc.mode_valid = 1;
    sc.set_connectors_ptr = (uint64_t)(uintptr_t)&conn; sc.count_connectors = 1;
    ioctl(fd, DRM_IOCTL_MODE_SETCRTC, &sc);

    if (getenv("LUMEN_SET_DATASPACE")) {
        set_prop(fd, PLANE, 53, 1, "standard=BT709");
        set_prop(fd, PLANE, 54, 2, "transfer=sRGB");
        set_prop(fd, PLANE, 55, 1, "range=Full");
    }
    struct { uint8_t r, g, b; const char *name; } col[] = {
        { 0, 0, 0, "BLACK" }, { 255, 0, 0, "RED" }, { 0, 255, 0, "GREEN" },
        { 0, 0, 255, "BLUE" }, { 255, 255, 255, "WHITE" },
    };
    printf("declared %s, pixels packed as %s, alpha bits %s\n", f, pf, opaque ? "set" : "zero");
    for (unsigned i = 0; i < sizeof col / sizeof col[0]; i++) {
        uint32_t v = pack(pf, col[i].r, col[i].g, col[i].b, opaque);
        for (uint32_t y = 0; y < H; y++) {
            uint32_t *row = (uint32_t *)(p + (size_t)y * c.pitch);
            for (uint32_t x = 0; x < W; x++) row[x] = v;
        }
        struct drm_mode_set_plane sp; memset(&sp, 0, sizeof sp);
        sp.plane_id = PLANE; sp.crtc_id = CRTC; sp.fb_id = fb.fb_id;
        sp.crtc_w = W; sp.crtc_h = H; sp.src_w = W << 16; sp.src_h = H << 16;
        ioctl(fd, DRM_IOCTL_MODE_SETPLANE, &sp);
        printf("  now showing: %s (word 0x%08x)\n", col[i].name, v);
        fflush(stdout);
        sleep(secs);
    }
    ioctl(fd, DRM_IOCTL_DROP_MASTER, 0);
    close(fd);
    return 0;
}
