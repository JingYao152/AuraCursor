// AuraCursor CGS feasibility probe.
// Minimal C probe because the local Command Line Tools SDK and Swift compiler
// are out of sync. The Swift package in ../Sources is the intended version.
//
// Build:
//   clang -O2 -Wall -Wextra -framework ApplicationServices -framework CoreGraphics \
//     spike/c/aura_spike.c -o spike/c/aura-spike-c
//
// Run `status` first. It is read-only and does not modify the cursor.

#include <ApplicationServices/ApplicationServices.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef int CGSConnectionID;

extern CGSConnectionID CGSMainConnectionID(void);
extern CGError CGSGetRegisteredCursorDataSize(CGSConnectionID, char *, size_t *);
extern CGError CGSCopyRegisteredCursorImages(CGSConnectionID, char *, CGSize *, CGPoint *,
                                              unsigned long *, CGFloat *, CFArrayRef *);
extern CGError CGSRegisterCursorWithImages(CGSConnectionID, char *, bool, bool, CGSize,
                                           CGPoint, unsigned long, CGFloat, CFArrayRef, int *);
extern CGError CGSSetRegisteredCursor(CGSConnectionID, char *, int *);
extern CGError CGSRemoveRegisteredCursor(CGSConnectionID, char *, bool);
extern CGError CGSSetSystemDefinedCursor(CGSConnectionID, int);
extern CGError CoreCursorUnregisterAll(CGSConnectionID);
extern CGError CoreCursorSet(CGSConnectionID, int);
extern void CGSSetDockCursorOverride(CGSConnectionID, bool);
extern CGError CGSGetCursorScale(CGSConnectionID, float *);
extern CGError CGSSetCursorScale(CGSConnectionID, float);

typedef struct {
    char key[256];
    CGSize size;
    CGPoint hotspot;
    unsigned long frameCount;
    CGFloat frameDuration;
    CFArrayRef images;
} CursorSnapshot;

static CGSConnectionID g_cid;

static const char *kDefaultKeys[] = {
    "com.apple.coregraphics.Arrow",
    "com.apple.coregraphics.ArrowS",
    "com.apple.coregraphics.IBeam",
    "com.apple.coregraphics.IBeamS",
};

static const char *kDefaultKey = "com.apple.coregraphics.Arrow";

static bool copy_cursor(const char *key, CursorSnapshot *out) {
    char name[512];
    snprintf(name, sizeof(name), "%s", key);

    size_t byteCount = 0;
    CGError err = CGSGetRegisteredCursorDataSize(g_cid, name, &byteCount);
    if (err != kCGErrorSuccess || byteCount == 0) {
        fprintf(stderr, "  %s: data size unavailable (err=%d, bytes=%zu)\n", key, err, byteCount);
        return false;
    }

    CFArrayRef images = NULL;
    err = CGSCopyRegisteredCursorImages(g_cid, name, &out->size, &out->hotspot,
                                       &out->frameCount, &out->frameDuration, &images);
    if (err != kCGErrorSuccess || images == NULL) {
        fprintf(stderr, "  %s: copy failed (err=%d)\n", key, err);
        return false;
    }

    snprintf(out->key, sizeof(out->key), "%s", key);
    out->images = images;
    return true;
}

static void print_snapshot(const CursorSnapshot *snap) {
    printf("  %s: ok size=%gx%g hotspot=(%g,%g) frames=%lu duration=%g images=%ld\n",
           snap->key, snap->size.width, snap->size.height,
           snap->hotspot.x, snap->hotspot.y,
           (unsigned long)snap->frameCount, snap->frameDuration,
           (long)CFArrayGetCount(snap->images));
}

static void reset_core_cursors(void) {
    CGError err = CoreCursorUnregisterAll(g_cid);
    printf("CoreCursorUnregisterAll: %d\n", err);
    for (int i = 0; i < 44; i++) {
        CoreCursorSet(g_cid, i);
    }
}

static void refresh_cursor(void) {
    CGSSetDockCursorOverride(g_cid, true);
    float scale = 1;
    if (CGSGetCursorScale(g_cid, &scale) == kCGErrorSuccess) {
        CGSSetCursorScale(g_cid, scale + 0.01f);
        CGSSetCursorScale(g_cid, scale);
    }
    CGSSetSystemDefinedCursor(g_cid, 0);
}

static bool register_cursor(const CursorSnapshot *snap) {
    char name[512];
    snprintf(name, sizeof(name), "%s", snap->key);

    int seed = 0;
    CGError err = CGSRegisterCursorWithImages(g_cid, name, true, true, snap->size,
                                              snap->hotspot, snap->frameCount,
                                              snap->frameDuration, snap->images, &seed);
    if (err != kCGErrorSuccess) {
        fprintf(stderr, "  %s: register failed (err=%d)\n", snap->key, err);
        return false;
    }

    err = CGSSetRegisteredCursor(g_cid, name, &seed);
    if (err != kCGErrorSuccess) {
        fprintf(stderr, "  warning: %s: activate returned %d\n", snap->key, err);
    }
    return true;
}

static CGImageRef make_test_image(size_t size) {
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, size, size, 8, size * 4,
                                                 colorSpace, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        return NULL;
    }

    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, size, size));
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    CGContextFillRect(context, CGRectMake(4, 4, size - 8, size - 8));
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillRect(context, CGRectMake(8, 8, size - 16, size - 16));

    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

static int cmd_status(void) {
    printf("%s\n", "CGS status (read-only)");
    for (size_t i = 0; i < sizeof(kDefaultKeys) / sizeof(kDefaultKeys[0]); i++) {
        CursorSnapshot snap = {0};
        if (copy_cursor(kDefaultKeys[i], &snap)) {
            print_snapshot(&snap);
            CFRelease(snap.images);
        }
    }
    return 0;
}

static int cmd_remove(const char *key) {
    char name[512];
    snprintf(name, sizeof(name), "%s", key);

    CGError err = CGSRemoveRegisteredCursor(g_cid, name, false);
    if (err == kCGErrorSuccess) {
        printf("removed %s\n", key);
        return 0;
    }

    CGError fallback = CGSSetSystemDefinedCursor(g_cid, 0);
    printf("remove %s returned %d; system arrow fallback returned %d\n",
           key, err, fallback);
    return fallback == kCGErrorSuccess ? 0 : 1;
}

static int cmd_apply(const char *key, int holdSeconds, int size) {
    CursorSnapshot original = {0};
    if (!copy_cursor(key, &original)) {
        fprintf(stderr, "Refusing to apply: cannot snapshot %s. Nothing changed.\n", key);
        return 1;
    }
    printf("snapshot before apply:\n");
    print_snapshot(&original);

    reset_core_cursors();

    CGImageRef image = make_test_image((size_t)size);
    if (image == NULL) {
        fprintf(stderr, "Cannot create test image.\n");
        CFRelease(original.images);
        return 1;
    }

    const void *items[1] = { image };
    CFArrayRef images = CFArrayCreate(kCFAllocatorDefault, items, 1, &kCFTypeArrayCallBacks);
    CursorSnapshot test = {0};
    snprintf(test.key, sizeof(test.key), "%s", key);
    test.size = CGSizeMake(size, size);
    test.hotspot = CGPointMake(0, 0);
    test.frameCount = 1;
    test.frameDuration = 0;
    test.images = images;

    int result = 0;
    if (!register_cursor(&test)) {
        result = 1;
    } else {
        refresh_cursor();
        printf("applied %dx%d test cursor; holding %d second(s)...\n", size, size, holdSeconds);
        sleep(holdSeconds > 0 ? (unsigned int)holdSeconds : 0);

        CursorSnapshot readback = {0};
        if (copy_cursor(key, &readback)) {
            bool match = readback.frameCount == 1 &&
                         readback.size.width == size && readback.size.height == size &&
                         readback.hotspot.x == 0 && readback.hotspot.y == 0;
            printf("readback: %s\n", match ? "MATCH" : "MISMATCH");
            print_snapshot(&readback);
            CFRelease(readback.images);
            if (!match) {
                result = 1;
            }
        } else {
            printf("readback: FAILED\n");
            result = 1;
        }

        if (register_cursor(&original)) {
            printf("restored original %s\n", key);
            reset_core_cursors();
            CGSSetDockCursorOverride(g_cid, false);
            CGSSetSystemDefinedCursor(g_cid, 0);
        } else {
            printf("restore via snapshot failed; removing %s\n", key);
            result = cmd_remove(key) == 0 ? result : 1;
        }
    }

    CFRelease(images);
    CGImageRelease(image);
    CFRelease(original.images);
    return result;
}

static void usage(void) {
    printf("aura-spike-c — AuraCursor CGS feasibility probe\n\n"
           "Usage:\n"
           "  aura-spike-c status\n"
           "  aura-spike-c apply [--key NAME] [--hold SECONDS] [--size PX]\n"
           "  aura-spike-c restore [--key NAME]\n\n"
           "Defaults:\n"
           "  --key      %s\n"
           "  --hold     3\n"
           "  --size     64\n\n"
           "Safety:\n"
           "  apply snapshots the target cursor in memory and refuses to run if the\n"
           "  snapshot cannot be read back. It restores before exit. Use a VM or a\n"
           "  test account.\n", kDefaultKey);
}

int main(int argc, char **argv) {
    g_cid = CGSMainConnectionID();

    if (argc < 2) {
        usage();
        return 2;
    }

    const char *command = argv[1];
    const char *key = kDefaultKey;
    int hold = 3;
    int size = 64;

    for (int i = 2; i < argc; i++) {
        if (strcmp(argv[i], "--key") == 0 && i + 1 < argc) {
            key = argv[++i];
        } else if (strcmp(argv[i], "--hold") == 0 && i + 1 < argc) {
            hold = atoi(argv[++i]);
        } else if (strcmp(argv[i], "--size") == 0 && i + 1 < argc) {
            size = atoi(argv[++i]);
        }
    }

    if (strcmp(command, "status") == 0) {
        return cmd_status();
    }
    if (strcmp(command, "apply") == 0) {
        return cmd_apply(key, hold, size);
    }
    if (strcmp(command, "restore") == 0 || strcmp(command, "remove") == 0) {
        return cmd_remove(key);
    }
    if (strcmp(command, "--help") == 0 || strcmp(command, "-h") == 0 ||
        strcmp(command, "help") == 0) {
        usage();
        return 0;
    }

    fprintf(stderr, "unknown command: %s\n", command);
    usage();
    return 2;
}
