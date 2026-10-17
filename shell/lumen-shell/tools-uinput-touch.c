// A virtual touchscreen, so input can be tested without a finger on the glass.
//
// Creates a uinput multitouch device with the panel's resolution, then taps or
// swipes. libinput (and therefore Qt's eglfs plugin) sees it as a real device,
// so this exercises the whole path: evdev -> libinput -> Qt -> hit test ->
// wl_touch to the client. That is the difference from calling
// QWaylandSeat::sendTouchPoint* by hand, which would skip our hit testing.
//
//   cc -O2 -o tools-uinput-touch tools-uinput-touch.c
//   ./tools-uinput-touch tap 540 1200
//   ./tools-uinput-touch doubletap 540 900             # double tap to sleep/wake
//   ./tools-uinput-touch swipe 540 1600 540 600 400     # x1 y1 x2 y2 ms
//   ./tools-uinput-touch click 540 1200                 # a pointer click
//   ./tools-uinput-touch key 59                         # a key by evdev code
//
// Coordinates are physical pixels (1080x2400 on bluejay).
#include <fcntl.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define W 1080
#define H 2400

static int fd;

static void emit(int type, int code, int value)
{
    struct input_event ev = { 0 };
    ev.type = type;
    ev.code = code;
    ev.value = value;
    if (write(fd, &ev, sizeof ev) != sizeof ev)
        perror("write");
}

static void sync_report(void) { emit(EV_SYN, SYN_REPORT, 0); }

static void nap(int ms)
{
    struct timespec ts = { ms / 1000, (long)(ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

static void abs_setup(int code, int min, int max)
{
    struct uinput_abs_setup abs = { 0 };
    abs.code = code;
    abs.absinfo.minimum = min;
    abs.absinfo.maximum = max;
    if (ioctl(fd, UI_ABS_SETUP, &abs) < 0)
        perror("UI_ABS_SETUP");
}

static void down(int x, int y)
{
    emit(EV_ABS, ABS_MT_SLOT, 0);
    emit(EV_ABS, ABS_MT_TRACKING_ID, 1);
    emit(EV_ABS, ABS_MT_POSITION_X, x);
    emit(EV_ABS, ABS_MT_POSITION_Y, y);
    emit(EV_ABS, ABS_MT_PRESSURE, 50);
    emit(EV_KEY, BTN_TOUCH, 1);
    emit(EV_ABS, ABS_X, x);
    emit(EV_ABS, ABS_Y, y);
    sync_report();
}

static void move(int x, int y)
{
    emit(EV_ABS, ABS_MT_SLOT, 0);
    emit(EV_ABS, ABS_MT_POSITION_X, x);
    emit(EV_ABS, ABS_MT_POSITION_Y, y);
    emit(EV_ABS, ABS_X, x);
    emit(EV_ABS, ABS_Y, y);
    sync_report();
}

static void up(void)
{
    emit(EV_ABS, ABS_MT_SLOT, 0);
    emit(EV_ABS, ABS_MT_TRACKING_ID, -1);
    emit(EV_KEY, BTN_TOUCH, 0);
    sync_report();
}

// A relative pointer and a keyboard, for telling "the client ignores touch"
// apart from "the client gets nothing".
static int pointer_click(int x, int y)
{
    fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return 1; }
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
    ioctl(fd, UI_SET_EVBIT, EV_REL);
    ioctl(fd, UI_SET_RELBIT, REL_X);
    ioctl(fd, UI_SET_RELBIT, REL_Y);
    ioctl(fd, UI_SET_RELBIT, REL_WHEEL);
    struct uinput_setup setup = { 0 };
    setup.id.bustype = BUS_VIRTUAL;
    setup.id.vendor = 0x1d6b;
    setup.id.product = 0x0002;
    strcpy(setup.name, "lumen virtual pointer");
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
        perror("uinput pointer"); return 1;
    }
    nap(1200);
    emit(EV_REL, REL_X, -4000); emit(EV_REL, REL_Y, -4000); sync_report();   // park at 0,0
    nap(80);
    emit(EV_REL, REL_X, x); emit(EV_REL, REL_Y, y); sync_report();
    nap(200);
    emit(EV_KEY, BTN_LEFT, 1); sync_report();
    nap(60);
    emit(EV_KEY, BTN_LEFT, 0); sync_report();
    printf("clicked %d,%d\n", x, y);
    nap(400);
    ioctl(fd, UI_DEV_DESTROY); close(fd);
    return 0;
}

static int keyboard_key_held(int code, int ms)
{
    fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return 1; }
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    for (int c = 1; c < 128; ++c)
        ioctl(fd, UI_SET_KEYBIT, c);
    struct uinput_setup setup = { 0 };
    setup.id.bustype = BUS_VIRTUAL;
    setup.id.vendor = 0x1d6b;
    setup.id.product = 0x0003;
    strcpy(setup.name, "lumen virtual keyboard");
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
        perror("uinput keyboard"); return 1;
    }
    nap(1200);
    emit(EV_KEY, code, 1); sync_report();
    nap(ms);                      /* long enough for a hold to register */
    emit(EV_KEY, code, 0); sync_report();
    printf("key %d held %dms\n", code, ms);
    nap(400);
    ioctl(fd, UI_DEV_DESTROY); close(fd);
    return 0;
}

static int keyboard_key(int code)
{
    fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return 1; }
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    for (int c = 1; c < 128; ++c)
        ioctl(fd, UI_SET_KEYBIT, c);
    struct uinput_setup setup = { 0 };
    setup.id.bustype = BUS_VIRTUAL;
    setup.id.vendor = 0x1d6b;
    setup.id.product = 0x0003;
    strcpy(setup.name, "lumen virtual keyboard");
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
        perror("uinput keyboard"); return 1;
    }
    nap(1200);
    emit(EV_KEY, code, 1); sync_report();
    nap(60);
    emit(EV_KEY, code, 0); sync_report();
    printf("key %d\n", code);
    nap(400);
    ioctl(fd, UI_DEV_DESTROY); close(fd);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: %s tap X Y | doubletap X Y [gap ms] | swipe X1 Y1 X2 Y2 [ms] | click X Y | key CODE | keyhold CODE MS\n",
                argv[0]);
        return 2;
    }
    if (!strcmp(argv[1], "click") && argc >= 4)
        return pointer_click(atoi(argv[2]), atoi(argv[3]));
    if (!strcmp(argv[1], "key") && argc >= 3)
        return keyboard_key(atoi(argv[2]));
    if (!strcmp(argv[1], "keyhold") && argc >= 4)
        return keyboard_key_held(atoi(argv[2]), atoi(argv[3]));

    fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) {
        perror("open /dev/uinput");
        return 1;
    }

    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);   // a touchscreen, not a pad
    for (int code = 0; code < 2; ++code)
        ioctl(fd, UI_SET_ABSBIT, code == 0 ? ABS_X : ABS_Y);
    ioctl(fd, UI_SET_ABSBIT, ABS_MT_SLOT);
    ioctl(fd, UI_SET_ABSBIT, ABS_MT_TRACKING_ID);
    ioctl(fd, UI_SET_ABSBIT, ABS_MT_POSITION_X);
    ioctl(fd, UI_SET_ABSBIT, ABS_MT_POSITION_Y);
    ioctl(fd, UI_SET_ABSBIT, ABS_MT_PRESSURE);

    abs_setup(ABS_X, 0, W - 1);
    abs_setup(ABS_Y, 0, H - 1);
    abs_setup(ABS_MT_POSITION_X, 0, W - 1);
    abs_setup(ABS_MT_POSITION_Y, 0, H - 1);
    abs_setup(ABS_MT_SLOT, 0, 9);
    abs_setup(ABS_MT_TRACKING_ID, 0, 65535);
    abs_setup(ABS_MT_PRESSURE, 0, 255);

    struct uinput_setup setup = { 0 };
    setup.id.bustype = BUS_VIRTUAL;
    setup.id.vendor = 0x1d6b;
    setup.id.product = 0x0001;
    strcpy(setup.name, "lumen virtual touchscreen");
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0) {
        perror("UI_DEV_SETUP");
        return 1;
    }
    if (ioctl(fd, UI_DEV_CREATE) < 0) {
        perror("UI_DEV_CREATE");
        return 1;
    }

    nap(1200);   // let udev and libinput notice the device

    if (!strcmp(argv[1], "tap") && argc >= 4) {
        int x = atoi(argv[2]), y = atoi(argv[3]);
        down(x, y);
        nap(60);
        up();
        printf("tapped %d,%d\n", x, y);
    } else if (!strcmp(argv[1], "doubletap") && argc >= 4) {
        /* Two taps on one device, close enough together to be a double tap.
           Running `tap` twice cannot do it: each run makes a new uinput device
           and waits for udev, which is well over a second, and the two taps
           arrive from different devices. */
        int x = atoi(argv[2]), y = atoi(argv[3]);
        int gap = argc > 4 ? atoi(argv[4]) : 120;
        for (int i = 0; i < 2; ++i) {
            down(x, y);
            nap(50);
            up();
            if (i == 0)
                nap(gap);
        }
        printf("double tapped %d,%d\n", x, y);
    } else if ((!strcmp(argv[1], "swipe") || !strcmp(argv[1], "swipehold")) && argc >= 6) {
        int x1 = atoi(argv[2]), y1 = atoi(argv[3]);
        int x2 = atoi(argv[4]), y2 = atoi(argv[5]);
        int ms = argc > 6 ? atoi(argv[6]) : 300;
        /* swipehold rests at the end before lifting, which is what a thumb
           does and what the shell's hold gestures wait for. */
        int hold = !strcmp(argv[1], "swipehold") ? (argc > 7 ? atoi(argv[7]) : 600) : 0;
        int steps = 24;
        down(x1, y1);
        for (int i = 1; i <= steps; ++i) {
            move(x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps);
            nap(ms / steps);
        }
        if (hold)
            nap(hold);
        up();
        printf("swiped %d,%d -> %d,%d in %d ms (hold %d)\n", x1, y1, x2, y2, ms, hold);
    } else {
        fprintf(stderr, "bad arguments\n");
        return 2;
    }

    nap(400);   // let the events drain before the device disappears
    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    return 0;
}
