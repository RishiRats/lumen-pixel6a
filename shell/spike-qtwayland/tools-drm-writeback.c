/* Measure what the gs101 DPU actually outputs, instead of judging colours in
 * photographs. The driver exposes a writeback connector (card0-Writeback-1):
 * it captures the COMPOSED frame into a buffer we can read back numerically.
 *
 * Puts known patches into a plane framebuffer, commits atomically with the
 * writeback connector attached, waits on the out-fence, then prints
 * input -> output for each patch. A few dozen exact pairs let the transform be
 * solved directly, which five rounds of photo-fitting could not do.
 *
 * Writeback is atomic-only, so this does the full atomic path by hand: client
 * caps, property lookup by name, a mode blob, and one DRM_IOCTL_MODE_ATOMIC.
 *
 *   cc -O2 -o drm-writeback tools-drm-writeback.c
 *   sudo ./drm-writeback [src_fourcc] [dst_fourcc]
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdint.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

/* ---- uapi bits we need (no libdrm headers on the device) ---- */
struct drm_set_client_cap { uint64_t capability, value; };
#define DRM_IOCTL_SET_CLIENT_CAP _IOW('d', 0x0d, struct drm_set_client_cap)
#define DRM_CLIENT_CAP_UNIVERSAL_PLANES 2
#define DRM_CLIENT_CAP_ATOMIC 3
#define DRM_CLIENT_CAP_WRITEBACK_CONNECTORS 5

struct drm_mode_card_res {
    uint64_t fb_id_ptr, crtc_id_ptr, connector_id_ptr, encoder_id_ptr;
    uint32_t count_fbs, count_crtcs, count_connectors, count_encoders;
    uint32_t min_width, max_width, min_height, max_height;
};
#define DRM_IOCTL_MODE_GETRESOURCES _IOWR('d', 0xA0, struct drm_mode_card_res)

struct drm_mode_modeinfo {
    uint32_t clock;
    uint16_t hdisplay, hsync_start, hsync_end, htotal, hskew;
    uint16_t vdisplay, vsync_start, vsync_end, vtotal, vscan;
    uint32_t vrefresh, flags, type; char name[32];
};
struct drm_mode_get_connector {
    uint64_t encoders_ptr, modes_ptr, props_ptr, prop_values_ptr;
    uint32_t count_modes, count_props, count_encoders;
    uint32_t encoder_id, connector_id, connector_type, connector_type_id;
    uint32_t connection, mm_width, mm_height, subpixel, pad;
};
#define DRM_IOCTL_MODE_GETCONNECTOR _IOWR('d', 0xA7, struct drm_mode_get_connector)
struct drm_mode_get_encoder {
    uint32_t encoder_id, encoder_type, crtc_id, possible_crtcs, possible_clones;
};
#define DRM_IOCTL_MODE_GETENCODER _IOWR('d', 0xA6, struct drm_mode_get_encoder)
struct drm_mode_get_blob { uint32_t blob_id, length; uint64_t data; };
#define DRM_IOCTL_MODE_GETPROPBLOB _IOWR('d', 0xAC, struct drm_mode_get_blob)
#define DRM_MODE_CONNECTOR_WRITEBACK 18

struct drm_mode_obj_get_properties {
    uint64_t props_ptr, prop_values_ptr;
    uint32_t count_props, obj_id, obj_type;
};
#define DRM_IOCTL_MODE_OBJ_GETPROPERTIES _IOWR('d', 0xB9, struct drm_mode_obj_get_properties)
struct drm_mode_get_property {
    uint64_t values_ptr, enum_blob_ptr;
    uint32_t prop_id, flags; char name[32];
    uint32_t count_values, count_enum_blobs;
};
#define DRM_IOCTL_MODE_GETPROPERTY _IOWR('d', 0xAA, struct drm_mode_get_property)

struct drm_mode_create_blob { uint64_t data; uint32_t length, blob_id; };
#define DRM_IOCTL_MODE_CREATEPROPBLOB _IOWR('d', 0xBD, struct drm_mode_create_blob)

struct drm_mode_atomic {
    uint32_t flags, count_objs;
    uint64_t objs_ptr, count_props_ptr, props_ptr, prop_values_ptr, reserved, user_data;
};
#define DRM_IOCTL_MODE_ATOMIC _IOWR('d', 0xBC, struct drm_mode_atomic)
#define DRM_MODE_ATOMIC_ALLOW_MODESET 0x0400

struct drm_mode_create_dumb { uint32_t height, width, bpp, flags, handle, pitch; uint64_t size; };
struct drm_mode_map_dumb { uint32_t handle, pad; uint64_t offset; };
struct drm_mode_fb_cmd2 {
    uint32_t fb_id, width, height, pixel_format, flags;
    uint32_t handles[4], pitches[4], offsets[4]; uint64_t modifier[4];
};
#define DRM_IOCTL_MODE_CREATE_DUMB _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB    _IOWR('d', 0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_ADDFB2      _IOWR('d', 0xB8, struct drm_mode_fb_cmd2)
#define DRM_IOCTL_SET_MASTER       _IO('d', 0x1e)

#define DRM_MODE_OBJECT_CRTC      0xcccccccc
#define DRM_MODE_OBJECT_CONNECTOR 0xc0c0c0c0
#define DRM_MODE_OBJECT_PLANE     0xeeeeeeee

#define W 1080
#define H 2400
#define BUFW 1088           /* the DPP walks rows at fb-width*4, see DECISIONS 027 */
#define CRTC_ID 163
#define CONN_ID 190
#define PLANE_ID 48

static uint32_t fourcc(const char *f)
{ return (uint32_t)f[0] | ((uint32_t)f[1]<<8) | ((uint32_t)f[2]<<16) | ((uint32_t)f[3]<<24); }

/* find a property id by name on an object */
static uint32_t prop_id(int fd, uint32_t obj, uint32_t type, const char *want, uint64_t *cur)
{
    struct drm_mode_obj_get_properties op;
    memset(&op, 0, sizeof op);
    op.obj_id = obj; op.obj_type = type;
    if (ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &op) < 0) return 0;
    uint32_t *ids = calloc(op.count_props, 4);
    uint64_t *vals = calloc(op.count_props, 8);
    op.props_ptr = (uint64_t)(uintptr_t)ids;
    op.prop_values_ptr = (uint64_t)(uintptr_t)vals;
    if (ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &op) < 0) { free(ids); free(vals); return 0; }
    uint32_t found = 0;
    for (uint32_t i = 0; i < op.count_props && !found; i++) {
        struct drm_mode_get_property gp;
        memset(&gp, 0, sizeof gp);
        gp.prop_id = ids[i];
        if (ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &gp) < 0) continue;
        if (!strcmp(gp.name, want)) { found = ids[i]; if (cur) *cur = vals[i]; }
    }
    free(ids); free(vals);
    return found;
}

/* a dumb buffer plus its framebuffer */
struct buf { uint32_t handle, fb, pitch; uint8_t *map; size_t len; };

static int make_buf(int fd, uint32_t w, uint32_t h, uint32_t fmt, struct buf *b)
{
    struct drm_mode_create_dumb c; memset(&c, 0, sizeof c);
    c.width = w; c.height = h; c.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) { perror("CREATE_DUMB"); return -1; }
    struct drm_mode_map_dumb m = { .handle = c.handle };
    if (ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &m) < 0) { perror("MAP_DUMB"); return -1; }
    b->map = mmap(NULL, c.size, PROT_READ|PROT_WRITE, MAP_SHARED, fd, m.offset);
    if (b->map == MAP_FAILED) { perror("mmap"); return -1; }
    b->handle = c.handle; b->pitch = c.pitch; b->len = c.size;
    struct drm_mode_fb_cmd2 f; memset(&f, 0, sizeof f);
    f.width = w; f.height = h; f.pixel_format = fmt;
    f.handles[0] = c.handle; f.pitches[0] = c.pitch;
    if (ioctl(fd, DRM_IOCTL_MODE_ADDFB2, &f) < 0) { perror("ADDFB2"); return -1; }
    b->fb = f.fb_id;
    return 0;
}

/* the patches we measure: corners, neutral axis, and the mixtures that break */
static const struct { uint8_t r, g, b; const char *name; } patch[] = {
    {255,0,0,"red"}, {0,255,0,"green"}, {0,0,255,"blue"}, {255,255,255,"white"},
    {0,0,0,"black"}, {128,128,128,"grey128"}, {32,32,32,"grey32"}, {16,16,16,"grey16"},
    {0,0x50,0xef,"#0050ef"}, {0xef,0x50,0,"#ef5000"}, {0x50,0xef,0,"#50ef00"}, {0,0xef,0x50,"#00ef50"},
    {255,255,0,"yellow"}, {0,255,255,"cyan"}, {255,0,255,"magenta"}, {200,200,255,"paleblue"},
};
#define NPATCH ((int)(sizeof patch / sizeof patch[0]))

int main(int argc, char **argv)
{
    const char *srcf = argc > 1 ? argv[1] : "BA24";
    const char *dstf = argc > 2 ? argv[2] : "XR24";

    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) { perror("open card0"); return 1; }
    ioctl(fd, DRM_IOCTL_SET_MASTER, 0);
    struct drm_set_client_cap cap;
    cap.capability = DRM_CLIENT_CAP_UNIVERSAL_PLANES; cap.value = 1;
    ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap);
    cap.capability = DRM_CLIENT_CAP_ATOMIC; cap.value = 1;
    if (ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap) < 0) { perror("CLIENT_CAP ATOMIC"); return 1; }
    cap.capability = DRM_CLIENT_CAP_WRITEBACK_CONNECTORS; cap.value = 1;
    if (ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap) < 0) { perror("CLIENT_CAP WRITEBACK"); return 1; }

    /* find the writeback connector */
    struct drm_mode_card_res res; memset(&res, 0, sizeof res);
    if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) < 0) { perror("GETRESOURCES"); return 1; }
    uint32_t *conns = calloc(res.count_connectors, 4);
    res.connector_id_ptr = (uint64_t)(uintptr_t)conns;
    res.count_fbs = res.count_crtcs = res.count_encoders = 0;
    res.fb_id_ptr = res.crtc_id_ptr = res.encoder_id_ptr = 0;
    if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) < 0) { perror("GETRESOURCES 2"); return 1; }
    uint32_t wb = 0;
    for (uint32_t i = 0; i < res.count_connectors; i++) {
        struct drm_mode_get_connector gc; memset(&gc, 0, sizeof gc);
        gc.connector_id = conns[i];
        if (ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &gc) < 0) continue;
        printf("  connector %u type %u\n", conns[i], gc.connector_type);
        if (gc.connector_type == DRM_MODE_CONNECTOR_WRITEBACK) wb = conns[i];
    }
    if (!wb) { printf("no writeback connector found\n"); return 1; }
    printf("writeback connector = %u\n", wb);

    /* what can this writeback actually do? */
    {
        struct drm_mode_get_connector gc; memset(&gc, 0, sizeof gc);
        gc.connector_id = wb;
        ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &gc);
        uint32_t *encs = calloc(gc.count_encoders ? gc.count_encoders : 1, 4);
        gc.encoders_ptr = (uint64_t)(uintptr_t)encs;
        gc.count_modes = 0; gc.modes_ptr = 0;
        gc.count_props = 0; gc.props_ptr = gc.prop_values_ptr = 0;
        ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &gc);
        for (uint32_t i = 0; i < gc.count_encoders; i++) {
            struct drm_mode_get_encoder ge; memset(&ge, 0, sizeof ge);
            ge.encoder_id = encs[i];
            if (ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &ge) == 0)
                printf("  wb encoder %u: possible_crtcs=0x%x current_crtc=%u\n",
                       encs[i], ge.possible_crtcs, ge.crtc_id);
        }
        free(encs);
        uint64_t fmt_blob = 0;
        uint32_t pf = prop_id(fd, wb, DRM_MODE_OBJECT_CONNECTOR,
                              "WRITEBACK_PIXEL_FORMATS", &fmt_blob);
        if (pf && fmt_blob) {
            struct drm_mode_get_blob gb; memset(&gb, 0, sizeof gb);
            gb.blob_id = (uint32_t)fmt_blob;
            if (ioctl(fd, DRM_IOCTL_MODE_GETPROPBLOB, &gb) == 0 && gb.length) {
                uint32_t *f = calloc(1, gb.length);
                gb.data = (uint64_t)(uintptr_t)f;
                if (ioctl(fd, DRM_IOCTL_MODE_GETPROPBLOB, &gb) == 0) {
                    printf("  wb accepts %u formats:", gb.length / 4);
                    for (uint32_t i = 0; i < gb.length / 4; i++)
                        printf(" %.4s", (const char *)&f[i]);
                    printf("\n");
                }
                free(f);
            }
        }
        /* which CRTCs exist */
        printf("  crtcs on this device:");
        struct drm_mode_card_res r2; memset(&r2, 0, sizeof r2);
        ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &r2);
        uint32_t *cr = calloc(r2.count_crtcs ? r2.count_crtcs : 1, 4);
        r2.crtc_id_ptr = (uint64_t)(uintptr_t)cr;
        r2.count_connectors = r2.count_fbs = r2.count_encoders = 0;
        r2.connector_id_ptr = r2.fb_id_ptr = r2.encoder_id_ptr = 0;
        ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &r2);
        for (uint32_t i = 0; i < r2.count_crtcs; i++) printf(" %u", cr[i]);
        printf("\n");
        free(cr);
        if (getenv("LUMEN_WB_INFO_ONLY")) return 0;
    }

    /* source: the patches, laid out as horizontal bands */
    struct buf src, dst;
    if (make_buf(fd, BUFW, H, fourcc(srcf), &src) < 0) return 1;
    if (make_buf(fd, W, H, fourcc(dstf), &dst) < 0) return 1;
    const uint32_t band = H / NPATCH;
    for (uint32_t y = 0; y < H; y++) {
        uint32_t *row = (uint32_t *)(src.map + (size_t)y * src.pitch);
        int i = y / band; if (i >= NPATCH) i = NPATCH - 1;
        uint32_t v = 0xff000000u | ((uint32_t)patch[i].r << 16)
                   | ((uint32_t)patch[i].g << 8) | patch[i].b;
        for (uint32_t x = 0; x < W; x++) row[x] = v;
    }
    memset(dst.map, 0, dst.len);

    /* mode blob */
    struct drm_mode_modeinfo mode = { .clock=168498, .hdisplay=1080, .hsync_start=1112,
        .hsync_end=1124, .htotal=1150, .vdisplay=2400, .vsync_start=2412, .vsync_end=2416,
        .vtotal=2442, .vrefresh=60, .flags=0, .type=0x48 };
    strcpy(mode.name, "1080x2400x60");
    struct drm_mode_create_blob blob = { .data = (uint64_t)(uintptr_t)&mode,
                                         .length = sizeof mode };
    if (ioctl(fd, DRM_IOCTL_MODE_CREATEPROPBLOB, &blob) < 0) { perror("CREATEPROPBLOB"); return 1; }

    /* property ids */
    uint32_t p_mode   = prop_id(fd, CRTC_ID, DRM_MODE_OBJECT_CRTC, "MODE_ID", NULL);
    uint32_t p_active = prop_id(fd, CRTC_ID, DRM_MODE_OBJECT_CRTC, "ACTIVE", NULL);
    uint32_t c_crtc   = prop_id(fd, CONN_ID, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID", NULL);
    uint32_t w_crtc   = prop_id(fd, wb, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID", NULL);
    uint32_t w_fb     = prop_id(fd, wb, DRM_MODE_OBJECT_CONNECTOR, "WRITEBACK_FB_ID", NULL);
    uint32_t w_fence  = prop_id(fd, wb, DRM_MODE_OBJECT_CONNECTOR, "WRITEBACK_OUT_FENCE_PTR", NULL);
    struct { const char *n; uint32_t id; } pp[] = {
        {"FB_ID",0},{"CRTC_ID",0},{"SRC_X",0},{"SRC_Y",0},{"SRC_W",0},{"SRC_H",0},
        {"CRTC_X",0},{"CRTC_Y",0},{"CRTC_W",0},{"CRTC_H",0},
    };
    for (unsigned i = 0; i < sizeof pp / sizeof pp[0]; i++)
        pp[i].id = prop_id(fd, PLANE_ID, DRM_MODE_OBJECT_PLANE, pp[i].n, NULL);
    printf("props: MODE_ID=%u ACTIVE=%u conn.CRTC_ID=%u wb.CRTC_ID=%u WB_FB=%u WB_FENCE=%u\n",
           p_mode, p_active, c_crtc, w_crtc, w_fb, w_fence);
    if (!p_mode || !p_active || !c_crtc || !w_crtc || !w_fb) { printf("missing properties\n"); return 1; }

    int32_t fence = -1;
    uint32_t objs[4]  = { CRTC_ID, CONN_ID, PLANE_ID, wb };
    uint32_t nprops[4] = { 2, 1, 10, w_fence ? 3 : 2 };
    uint32_t props[32]; uint64_t vals[32]; int n = 0;
    props[n] = p_mode;   vals[n++] = blob.blob_id;
    props[n] = p_active; vals[n++] = 1;
    props[n] = c_crtc;   vals[n++] = CRTC_ID;
    uint64_t pv[10] = { src.fb, CRTC_ID, 0, 0, (uint64_t)W<<16, (uint64_t)H<<16, 0, 0, W, H };
    for (int i = 0; i < 10; i++) { props[n] = pp[i].id; vals[n++] = pv[i]; }
    props[n] = w_crtc; vals[n++] = CRTC_ID;
    props[n] = w_fb;   vals[n++] = dst.fb;
    if (w_fence) { props[n] = w_fence; vals[n++] = (uint64_t)(uintptr_t)&fence; }

    struct drm_mode_atomic at; memset(&at, 0, sizeof at);
    at.flags = DRM_MODE_ATOMIC_ALLOW_MODESET;
    at.count_objs = 4;
    at.objs_ptr = (uint64_t)(uintptr_t)objs;
    at.count_props_ptr = (uint64_t)(uintptr_t)nprops;
    at.props_ptr = (uint64_t)(uintptr_t)props;
    at.prop_values_ptr = (uint64_t)(uintptr_t)vals;
    if (ioctl(fd, DRM_IOCTL_MODE_ATOMIC, &at) < 0) {
        printf("ATOMIC commit failed: %s\n", strerror(errno));
        return 1;
    }
    printf("atomic commit ok (writeback armed, fence fd %d)\n", fence);
    if (fence >= 0) {
        struct pollfd pfd = { .fd = fence, .events = POLLIN };
        printf("  fence wait: %s\n", poll(&pfd, 1, 2000) > 0 ? "signalled" : "timeout");
        close(fence);
    } else {
        usleep(300000);
    }

    printf("\n  %-10s %-16s %s\n", "patch", "written (RGB)", "captured by writeback (RGB)");
    for (int i = 0; i < NPATCH; i++) {
        uint32_t y = i * band + band / 2;
        const uint8_t *px = dst.map + (size_t)y * dst.pitch + (size_t)(W / 2) * 4;
        printf("  %-10s %3u,%3u,%3u        b0=%02x b1=%02x b2=%02x b3=%02x\n",
               patch[i].name, patch[i].r, patch[i].g, patch[i].b, px[0], px[1], px[2], px[3]);
    }
    return 0;
}
