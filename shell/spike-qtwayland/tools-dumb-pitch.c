/* What pitch does the exynos kernel itself choose for a 1080x2400 XRGB8888
 * dumb buffer? Qt's gbm buffer has pitch 4352 while 1080*4 = 4320; if the
 * kernel also says 4352 then that padding is native and cannot explain the
 * skew. Raw ioctls, no libdrm headers needed. */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdint.h>
#include <sys/ioctl.h>

struct drm_mode_create_dumb {
    uint32_t height, width, bpp, flags;
    uint32_t handle, pitch;
    uint64_t size;
};
struct drm_mode_destroy_dumb { uint32_t handle; };

#define DRM_IOCTL_MODE_CREATE_DUMB  _IOWR('d', 0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_DESTROY_DUMB _IOWR('d', 0xB4, struct drm_mode_destroy_dumb)

static void probe(int fd, uint32_t w, uint32_t h, const char *label)
{
    struct drm_mode_create_dumb c;
    memset(&c, 0, sizeof c);
    c.width = w; c.height = h; c.bpp = 32;
    if (ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) {
        printf("  %-18s CREATE_DUMB failed: %s\n", label, strerror(errno));
        return;
    }
    printf("  %-18s %ux%u bpp32 -> pitch=%u (w*4=%u, padding=%d)  size=%llu\n",
           label, w, h, c.pitch, w * 4, (int)c.pitch - (int)(w * 4),
           (unsigned long long)c.size);
    struct drm_mode_destroy_dumb d = { .handle = c.handle };
    ioctl(fd, DRM_IOCTL_MODE_DESTROY_DUMB, &d);
}

int main(void)
{
    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) { printf("open card0: %s\n", strerror(errno)); return 1; }
    printf("kernel-chosen dumb-buffer pitches on exynos:\n");
    probe(fd, 1080, 2400, "panel native");
    probe(fd, 1088, 2400, "1088 (64-aligned)");
    probe(fd, 64, 64, "tiny");
    close(fd);
    return 0;
}
