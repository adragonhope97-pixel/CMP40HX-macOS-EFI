#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#include <math.h>

@interface Row : NSObject { @public double t, p, c; int u; double tmp; } @end
@implementation Row @end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 4) return 1;
        NSString *csv = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:nil];
        NSString *title = [NSString stringWithUTF8String:argv[2]];
        NSString *out = [NSString stringWithUTF8String:argv[3]];
        NSArray *lines = [csv componentsSeparatedByString:@"\n"];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *ln in lines) {
            NSArray *parts = [ln componentsSeparatedByString:@","];
            if (parts.count < 5) continue;
            double first = [parts[0] doubleValue];
            if (first == 0 && [[parts[0] substringToIndex:1] isEqual:@"t"]) continue;
            Row *r = [Row new]; r->t=[parts[0] doubleValue]; r->p=[parts[1] doubleValue]; r->c=[parts[2] doubleValue]; r->u=[parts[3] intValue]; r->tmp=[parts[4] doubleValue];
            [rows addObject:r];
        }
        double maxT = 17, maxP = 160;
        for (Row *r in rows) if (r->t > maxT) maxT = r->t;
        int W = 1200, H = 720;
        NSImage *img = [[NSImage alloc] initWithSize:NSMakeSize(W, H)];
        [img lockFocus];
        [[NSColor whiteColor] setFill];
        NSRectFill(NSMakeRect(0, 0, W, H));
        NSDictionary *tf = @{NSFontAttributeName:[NSFont boldSystemFontOfSize:24], NSForegroundColorAttributeName:[NSColor blackColor]};
        NSDictionary *lf = @{NSFontAttributeName:[NSFont systemFontOfSize:15], NSForegroundColorAttributeName:[NSColor darkGrayColor]};
        [title drawAtPoint:NSMakePoint(50, H-50) withAttributes:tf];
        [@"非 root RUSD 直读 40HX 硬件遥测：功耗(W) / 核心频率(MHz) / GPU 利用率(%)" drawAtPoint:NSMakePoint(50, H-80) withAttributes:lf];

        double L = 90, R = W-90, B = 100, T = H-115;
        // grid + Y ticks (0..160W, MHz scaled to /10 so 1950MHz fits same axis -> label clearly)
        for (int v=0; v<=160; v+=20) {
            double y = B + (T-B)*(double)v/maxP;
            [[NSColor colorWithWhite:0.9 alpha:1] setStroke];
            NSBezierPath *g = [NSBezierPath bezierPath]; [g moveToPoint:NSMakePoint(L,y)]; [g lineToPoint:NSMakePoint(R,y)]; [g stroke];
            [[NSString stringWithFormat:@"%dW / %dMHz", v, v*12] drawAtPoint:NSMakePoint(8, y-8) withAttributes:lf];
        }
        for (int s=0; s<=16; s+=2) {
            double x = L + (R-L)*(double)s/maxT;
            NSString *lbl = [NSString stringWithFormat:@"%ds", s];
            [lbl drawAtPoint:NSMakePoint(x-10, B-25) withAttributes:lf];
        }
        // border
        [[NSColor blackColor] setStroke]; NSBezierPath *box = [NSBezierPath bezierPathWithRect:NSMakeRect(L, B, R-L, T-B)]; [box stroke];

        // draw power (red), core/12 (blue), util*1.5? util 0-100 -> scale to maxP (100 -> 100 on axis)
        for (int series=0; series<3; series++) {
            NSBezierPath *bp = [NSBezierPath bezierPath];
            [bp setLineWidth:2.6];
            if (series==0) [[NSColor systemRedColor] setStroke];
            else if (series==1) [[NSColor systemBlueColor] setStroke];
            else [[NSColor systemGreenColor] setStroke];
            for (NSUInteger i=0;i<rows.count;i++) {
                Row *r = rows[i];
                double val = series==0 ? r->p : (series==1 ? r->c/12.0 : r->u);
                double x = L + (R-L)*(r->t/maxT), y = B + (T-B)*(val/maxP);
                if (i==0) [bp moveToPoint:NSMakePoint(x,y)]; else [bp lineToPoint:NSMakePoint(x,y)];
            }
            [bp stroke];
        }
        double px = L+40, py = B-55;
        [[NSColor systemRedColor] setFill]; NSRectFill(NSMakeRect(px,py+4,18,6));
        [@"功耗 (W, 0-160)" drawAtPoint:NSMakePoint(px+26, py) withAttributes:lf];
        [[NSColor systemBlueColor] setFill]; NSRectFill(NSMakeRect(px+170,py+4,18,6));
        [@"核心频率 (MHz÷12 刻度，标签已换算)" drawAtPoint:NSMakePoint(px+196, py) withAttributes:lf];
        [[NSColor systemGreenColor] setFill]; NSRectFill(NSMakeRect(px+520,py+4,18,6));
        [@"GPU 利用率 (%)" drawAtPoint:NSMakePoint(px+546, py) withAttributes:lf];

        [img unlockFocus];
        NSData *tiff = [img TIFFRepresentation];
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:out atomically:YES];
        printf("wrote %s rows=%lu\n", argv[3], (unsigned long)rows.count);
    }
    return 0;
}
