/* One frame, many known colours: a 4x6 grid of patches. One photograph then
 * yields ~24 input->output pairs, instead of one colour per round trip.
 * Declared fourcc and pixel packing are both XRGB/BA24 as the shell uses. */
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
#define DRM_IOCTL_SET_MASTER       _IO('d', 0x1e)
#define DRM_IOCTL_MODE_SETCRTC     _IOWR('d', 0xA2, struct drm_mode_crtc)
#define DRM_IOCTL_MODE_CREATE_DUMB _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB    _IOWR('d', 0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_SETPLANE    _IOWR('d', 0xB7, struct drm_mode_set_plane)
#define DRM_IOCTL_MODE_ADDFB2      _IOWR('d', 0xB8, struct drm_mode_fb_cmd2)
/* Android dataspace properties: Unspecified by default in a bare KMS path,
 * always set by Android's composer HAL (BT709 / sRGB / Full). */
struct drm_mode_obj_set_property { uint64_t value; uint32_t prop_id, obj_id, obj_type; };
#define DRM_IOCTL_MODE_OBJ_SETPROPERTY _IOWR('d', 0xBA, struct drm_mode_obj_set_property)
#define DRM_MODE_OBJECT_PLANE 0xeeeeeeee
static void set_prop(int fd, uint32_t plane, uint32_t prop, uint64_t val, const char *name)
{
    struct drm_mode_obj_set_property sp = { .value = val, .prop_id = prop,
                                            .obj_id = plane, .obj_type = DRM_MODE_OBJECT_PLANE };
    printf("  %s -> %s\n", name,
           ioctl(fd, DRM_IOCTL_MODE_OBJ_SETPROPERTY, &sp) < 0 ? strerror(errno) : "ok");
}
#define BUFW 1088
#define W 1080
#define H 2400
#define CRTC 163
#define CONN 190
#define PLANE 48

static const struct { uint8_t r, g, b; } patch[24] = {
    {255,0,0},   {0,255,0},   {0,0,255},   {255,255,255},
    {128,0,0},   {0,128,0},   {0,0,128},   {128,128,128},
    {0,0x50,0xef}, {0xef,0x50,0},{0x50,0xef,0},{0,0xef,0x50},
    {64,0,0},    {0,64,0},    {0,0,64},    {32,32,32},
    {255,255,0}, {0,255,255}, {255,0,255}, {0,0,0},
    {200,200,255},{255,200,200},{200,255,200},{16,16,16},
};

int main(int argc, char **argv)
{
    const char *f = argc > 1 ? argv[1] : "BA24";
    int secs = argc > 2 ? atoi(argv[2]) : 90;
    uint32_t fourcc = (uint32_t)f[0] | ((uint32_t)f[1]<<8) | ((uint32_t)f[2]<<16) | ((uint32_t)f[3]<<24);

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

    const uint32_t cols = 4, rows = 6;
    const uint32_t cw = W / cols, ch = H / rows;
    for (uint32_t y = 0; y < H; y++) {
        uint32_t *row = (uint32_t *)(p + (size_t)y * c.pitch);
        uint32_t ry = y / ch; if (ry >= rows) ry = rows - 1;
        for (uint32_t x = 0; x < W; x++) {
            uint32_t rx = x / cw; if (rx >= cols) rx = cols - 1;
            const uint8_t gap = ((x % cw) < 6 || (y % ch) < 6);
            unsigned i = ry * cols + rx;
            uint32_t v = gap ? 0xff000000u
                             : (0xff000000u | ((uint32_t)patch[i].r << 16)
                                | ((uint32_t)patch[i].g << 8) | patch[i].b);
            row[x] = v;
        }
    }
    struct drm_mode_fb_cmd2 fb; memset(&fb, 0, sizeof fb);
    fb.width = BUFW; fb.height = H; fb.pixel_format = fourcc;
    fb.handles[0] = c.handle; fb.pitches[0] = c.pitch;
    if (ioctl(fd, DRM_IOCTL_MODE_ADDFB2, &fb) < 0) { printf("ADDFB2: %s\n", strerror(errno)); return 1; }
    struct drm_mode_modeinfo mode = { .clock=168498, .hdisplay=1080, .hsync_start=1112,
        .hsync_end=1124, .htotal=1150, .vdisplay=2400, .vsync_start=2412, .vsync_end=2416,
        .vtotal=2442, .vrefresh=60, .flags=0, .type=0x48 };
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
    struct drm_mode_set_plane sp; memset(&sp, 0, sizeof sp);
    sp.plane_id = PLANE; sp.crtc_id = CRTC; sp.fb_id = fb.fb_id;
    sp.crtc_w = W; sp.crtc_h = H; sp.src_w = W << 16; sp.src_h = H << 16;
    ioctl(fd, DRM_IOCTL_MODE_SETPLANE, &sp);

    printf("grid up (%s). rows top->bottom, 4 per row:\n", f);
    const char *names[24] = {
        "red","green","blue","white", "dkred","dkgreen","dkblue","grey128",
        "#0050ef","#ef5000","#50ef00","#00ef50", "red64","green64","blue64","grey32",
        "yellow","cyan","magenta","black", "paleblue","palered","palegreen","grey16" };
    for (int i = 0; i < 24; i++)
        printf("  [%d,%d] %-9s = rgb(%3u,%3u,%3u)\n", i/4, i%4, names[i],
               patch[i].r, patch[i].g, patch[i].b);
    fflush(stdout);
    sleep(secs);
    return 0;
}
