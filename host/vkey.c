#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <time.h>
#include <linux/uinput.h>

static void emit(int fd, int type, int code, int val) {
    struct input_event ie;
    memset(&ie, 0, sizeof(ie));
    ie.type = type; ie.code = code; ie.value = val;
    write(fd, &ie, sizeof(ie));
}
static void keyev(int fd, int code, int val) {
    emit(fd, EV_KEY, code, val);
    emit(fd, EV_SYN, SYN_REPORT, 0);
}
static void msleep(int ms) {
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

int main(int argc, char **argv) {
    int holdopen = argc > 1 && strcmp(argv[1], "hold") == 0;
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open uinput"); return 1; }
    fprintf(stderr, "step: uinput open ok\n");

    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) < 0) perror("setevbit key");
    if (ioctl(fd, UI_SET_EVBIT, EV_SYN) < 0) perror("setevbit syn");
    ioctl(fd, UI_SET_KEYBIT, KEY_LEFTCTRL);
    ioctl(fd, UI_SET_KEYBIT, KEY_V);
    fprintf(stderr, "step: evbits set\n");

    struct uinput_setup usetup;
    memset(&usetup, 0, sizeof(usetup));
    snprintf(usetup.name, UINPUT_MAX_NAME_SIZE, "insertbridge-vkbd");
    usetup.id.bustype = BUS_VIRTUAL;
    usetup.id.vendor = 1;
    usetup.id.product = 1;
    if (ioctl(fd, UI_DEV_SETUP, &usetup) < 0) perror("dev setup");
    if (ioctl(fd, UI_DEV_CREATE, 0) < 0) { perror("dev create"); return 1; }
    fprintf(stderr, "step: device created\n");

    msleep(600);
    if (holdopen) {
        fprintf(stderr, "step: emitting chord\n");
        keyev(fd, KEY_LEFTCTRL, 1); msleep(40);
        keyev(fd, KEY_V, 1);        msleep(40);
        keyev(fd, KEY_V, 0);        msleep(40);
        keyev(fd, KEY_LEFTCTRL, 0); msleep(80);
        fprintf(stderr, "step: chord emitted\n");
    }
    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    return 0;
}
