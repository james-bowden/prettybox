// Measure what one frame of the kandinsky-gentle-accent band actually costs to
// rasterise, in the same CoreGraphics that hs.canvas draws through.
//
// Hammerspoon cannot be reloaded to measure this directly -- the frame is on
// the user's only display and a runaway animation there is not acceptable --
// so this draws exactly the same scene, at the same retina backing size, into
// a CGBitmapContext, and times it. That is the dominant term in the CPU cost
// of an animated frame; the other term is the per-element attribute write
// across the Lua/ObjC bridge, which is measured separately.
//
//   clang -O2 -fobjc-arc -framework CoreGraphics -framework Foundation \
//         -o bench bench.m
//   ./bench /tmp/km_scene.txt 300 2
//
// Args: scene file, iterations, backing scale (2 = retina).

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

#define MAXPTS 4096

typedef struct {
    char kind;                 // S rect  F filled poly  C disc  G gradient  L stroked poly
    double a, b, c, d;         // rect / centre+radius
    double col[4], col2[4];
    double sw;
    int n;
    double pts[MAXPTS * 2];
} Elem;

static int readScene(const char *path, Elem **outEls) {
    FILE *f = fopen(path, "r");
    if (!f) { fprintf(stderr, "cannot open %s\n", path); exit(1); }
    int cap = 256, n = 0;
    Elem *els = calloc(cap, sizeof(Elem));
    char line[1 << 16];
    while (fgets(line, sizeof line, f)) {
        if (n == cap) { cap *= 2; els = realloc(els, cap * sizeof(Elem)); memset(els + n, 0, (cap - n) * sizeof(Elem)); }
        Elem *e = &els[n];
        char *p = line;
        e->kind = *p++;
        if (e->kind == 'S') {
            sscanf(p, "%lf %lf %lf %lf %lf %lf %lf %lf",
                   &e->a, &e->b, &e->c, &e->d,
                   &e->col[0], &e->col[1], &e->col[2], &e->col[3]);
        } else if (e->kind == 'C') {
            sscanf(p, "%lf %lf %lf %lf %lf %lf %lf",
                   &e->a, &e->b, &e->c,
                   &e->col[0], &e->col[1], &e->col[2], &e->col[3]);
        } else if (e->kind == 'G') {
            sscanf(p, "%lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf",
                   &e->a, &e->b, &e->c,
                   &e->col[0], &e->col[1], &e->col[2], &e->col[3],
                   &e->col2[0], &e->col2[1], &e->col2[2], &e->col2[3]);
        } else { // F or L: count, points..., colour, [width]
            int cnt; int off;
            sscanf(p, "%d%n", &cnt, &off); p += off;
            e->n = cnt;
            for (int i = 0; i < cnt * 2; i++) { sscanf(p, "%lf%n", &e->pts[i], &off); p += off; }
            for (int i = 0; i < 4; i++) { sscanf(p, "%lf%n", &e->col[i], &off); p += off; }
            if (e->kind == 'L') sscanf(p, "%lf", &e->sw);
        }
        n++;
    }
    fclose(f);
    *outEls = els;
    return n;
}

static void drawFrame(CGContextRef ctx, Elem *els, int n) {
    for (int i = 0; i < n; i++) {
        Elem *e = &els[i];
        if (e->kind == 'S') {
            CGContextSetRGBFillColor(ctx, e->col[0], e->col[1], e->col[2], e->col[3]);
            CGContextFillRect(ctx, CGRectMake(e->a, e->b, e->c, e->d));
        } else if (e->kind == 'C') {
            CGContextSetRGBFillColor(ctx, e->col[0], e->col[1], e->col[2], e->col[3]);
            CGContextFillEllipseInRect(ctx, CGRectMake(e->a - e->c, e->b - e->c, e->c * 2, e->c * 2));
        } else if (e->kind == 'G') {
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            CGFloat comps[8] = { e->col[0], e->col[1], e->col[2], e->col[3],
                                 e->col2[0], e->col2[1], e->col2[2], e->col2[3] };
            CGFloat locs[2] = { 0.0, 1.0 };
            CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
            CGContextSaveGState(ctx);
            CGContextAddEllipseInRect(ctx, CGRectMake(e->a - e->c, e->b - e->c, e->c * 2, e->c * 2));
            CGContextClip(ctx);
            CGContextDrawRadialGradient(ctx, g, CGPointMake(e->a, e->b), 0,
                                        CGPointMake(e->a, e->b), e->c, 0);
            CGContextRestoreGState(ctx);
            CGGradientRelease(g);
            CGColorSpaceRelease(cs);
        } else {
            CGContextBeginPath(ctx);
            CGContextMoveToPoint(ctx, e->pts[0], e->pts[1]);
            for (int k = 1; k < e->n; k++)
                CGContextAddLineToPoint(ctx, e->pts[k * 2], e->pts[k * 2 + 1]);
            if (e->kind == 'F') {
                CGContextSetRGBFillColor(ctx, e->col[0], e->col[1], e->col[2], e->col[3]);
                CGContextClosePath(ctx);
                CGContextFillPath(ctx);
            } else {
                CGContextSetRGBStrokeColor(ctx, e->col[0], e->col[1], e->col[2], e->col[3]);
                CGContextSetLineWidth(ctx, e->sw);
                CGContextSetLineCap(ctx, kCGLineCapRound);
                CGContextSetLineJoin(ctx, kCGLineJoinRound);
                CGContextStrokePath(ctx);
            }
        }
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        const char *path = argc > 1 ? argv[1] : "/tmp/km_scene.txt";
        int iters = argc > 2 ? atoi(argv[2]) : 200;
        double scale = argc > 3 ? atof(argv[3]) : 2.0;

        Elem *els; int n = readScene(path, &els);

        int W = (int)(1920 * scale), H = (int)(1057 * scale);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(NULL, W, H, 8, 0, cs,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Host);
        CGColorSpaceRelease(cs);
        if (!ctx) { fprintf(stderr, "no context\n"); return 1; }

        // warm up
        for (int i = 0; i < 10; i++) {
            CGContextClearRect(ctx, CGRectMake(0, 0, W, H));
            CGContextSaveGState(ctx);
            CGContextScaleCTM(ctx, scale, scale);
            drawFrame(ctx, els, n);
            CGContextRestoreGState(ctx);
        }
        CGContextFlush(ctx);

        double t0 = [[NSDate date] timeIntervalSince1970];
        for (int i = 0; i < iters; i++) {
            CGContextClearRect(ctx, CGRectMake(0, 0, W, H));
            CGContextSaveGState(ctx);
            CGContextScaleCTM(ctx, scale, scale);
            drawFrame(ctx, els, n);
            CGContextRestoreGState(ctx);
        }
        CGContextFlush(ctx);
        double t1 = [[NSDate date] timeIntervalSince1970];

        double ms = (t1 - t0) / iters * 1000.0;
        printf("%d elements, %dx%d backing (scale %.0f): %.3f ms/frame\n",
               n, W, H, scale, ms);
        for (int fps = 10; fps <= 30; fps += 5)
            printf("   at %2dfps -> %.2f%% of one core\n", fps, ms * fps / 10.0);
        CGContextRelease(ctx);
    }
    return 0;
}
