#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include "text/text.h"

// Resolve private faces without registering fonts outside this app.
static NSMutableDictionary<NSString *, id> *faces;
void moi_text_clear(void) { faces = nil; }

static NSFont *font_for(const char *file, int px, int weight) {
    if (!*file) {
        const NSFontWeight weights[] = {NSFontWeightUltraLight, NSFontWeightThin, NSFontWeightLight,
            NSFontWeightRegular, NSFontWeightMedium, NSFontWeightSemibold, NSFontWeightBold,
            NSFontWeightHeavy, NSFontWeightBlack};
        return [NSFont systemFontOfSize:px weight:weights[SDL_clamp((weight + 50) / 100, 1, 9) - 1]];
    }
    NSString *path = [NSString stringWithUTF8String:file];
    if (!path) return nil;
    if (!faces) faces = [NSMutableDictionary dictionary];
    if (!faces[path]) {
        NSURL *url = [NSURL fileURLWithPath:path];
        NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
        if (!descriptors.count) return nil;
        faces[path] = descriptors.firstObject;
    }
    return CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)faces[path], px, NULL));
}

// Core Text and the moi caret API both index UTF-16. At bidi boundaries
// select the edge that belongs to the current run.
static CGFloat edge(CTLineRef line, CFIndex index, CGFloat boundary) {
    CGFloat alternate;
    CGFloat x = CTLineGetOffsetForStringIndex(line, index, &alternate);
    return fabs(x - boundary) <= fabs(alternate - boundary) ? x : alternate;
}

static void stops(CTLineRef line, NSString *text, int pad, double *out) {
    NSArray *runs = (__bridge NSArray *)CTLineGetGlyphRuns(line);
    for (id object in runs) {
        CTRunRef run = (__bridge CTRunRef)object;
        CFRange range = CTRunGetStringRange(run);
        if (!CTRunGetGlyphCount(run)) continue;
        bool rtl = (CTRunGetStatus(run) & kCTRunStatusRightToLeft) != 0;
        CGPoint origin;
        CTRunGetPositions(run, CFRangeMake(0, 1), &origin);
        CGFloat left = origin.x;
        CGFloat right = left + CTRunGetTypographicBounds(run, CFRangeMake(0, 0), NULL, NULL, NULL);
        for (CFIndex i = range.location; i < range.location + range.length; ) {
            CFIndex next = i + (CFStringIsSurrogateHighCharacter([text characterAtIndex:i]) ? 2 : 1);
            CGFloat start = edge(line, i, rtl ? right : left);
            CGFloat end = edge(line, next, rtl ? left : right);
            for (; i < next; ++i) {
                out[2*i+2] = pad + start;
                out[2*i+3] = pad + end;
            }
        }
    }
}

static bool shape(const char *utf8, const char *file, int px, int weight, int units,
                  double *out, SDL_Surface **result, int foreground) {
    @autoreleasepool {
        NSString *text = [NSString stringWithUTF8String:utf8];
        NSFont *font = font_for(file, px, weight);
        if (!text || !font || (units >= 0 && text.length != (NSUInteger)units))
            return SDL_SetError("Invalid text, font or UTF-16 length");
        NSColor *ink = [NSColor colorWithSRGBRed:((foreground >> 16) & 255) / 255.0
                                           green:((foreground >> 8) & 255) / 255.0
                                            blue:(foreground & 255) / 255.0 alpha:1];
        NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:ink};
        NSAttributedString *value = [[NSAttributedString alloc] initWithString:text attributes:attributes];
        CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)value);
        if (!line) return false;
        CGFloat ascent, descent, leading;
        double width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
        int pad = 1 + px / 8;
        int w = (int)ceil(width) + 2 * pad;
        int h = (int)ceil(MAX(ascent + descent + leading, font.ascender - font.descender)) + 2 * pad;
        if (out) {
            out[0] = w;
            out[1] = h;
            if (units >= 0) stops(line, text, pad, out);
        }
        if (result) {
            if (w > 8192 || h > 4096 || w * h > 2097152) {
                CFRelease(line);
                return SDL_SetError("Text surface too large");
            }
            SDL_Surface *s = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_ARGB8888);
            if (s) {
                CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(s->pixels, w, h, 8, s->pitch, rgb,
                    kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
                CGColorSpaceRelease(rgb);
                if (ctx) {
                    CGContextClearRect(ctx, CGRectMake(0, 0, w, h));
                    CGContextSetTextPosition(ctx, pad, h - pad - ascent);
                    CTLineDraw(line, ctx);
                    CGContextRelease(ctx);
                    *result = s;
                } else SDL_DestroySurface(s);
            }
        }
        CFRelease(line);
        return !result || *result;
    }
}

bool moi_measure_text(const char *text, const char *file, int px, int weight, double *out) {
    return shape(text, file, px, weight, -1, out, NULL, 0xffffff);
}
bool moi_text_stops(const char *text, const char *file, int px, int units, double *out) {
    return shape(text, file, px, 400, units, out, NULL, 0xffffff);
}
SDL_Surface *moi_render_text(const char *text, const char *file, int px, int weight, int foreground) {
    SDL_Surface *result = NULL;
    shape(text, file, px, weight, -1, NULL, &result, foreground);
    return result;
}
