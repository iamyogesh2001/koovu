#!/usr/bin/env python3
"""Paint the Koovu installer window.

The picture is twice the window size and tagged at 144 dpi, so Finder shows
it sharp on a Retina display. The arrow sits in the gap between the two
icons placed by scripts/make-dmg.sh. Rebuild with:

    source venv/bin/activate
    python3 scripts/make_dmg_background.py
"""
import os
import sys

from AppKit import (
    NSBezierPath,
    NSBitmapImageRep,
    NSCalibratedRGBColorSpace,
    NSColor,
    NSCompositingOperationSourceOver,
    NSFont,
    NSFontAttributeName,
    NSForegroundColorAttributeName,
    NSGraphicsContext,
    NSImage,
    NSMutableParagraphStyle,
    NSParagraphStyleAttributeName,
    NSPNGFileType,
    NSShadow,
    NSShadowAttributeName,
)
from Foundation import NSMakePoint, NSMakeRect, NSString

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "dmg-art.png")
OUT = os.path.join(ROOT, "assets", "dmg-background.png")

# Points of the Finder content. Pixels are double, for Retina.
# Keep these in step with the icon positions in scripts/make-dmg.sh.
WIN_W, WIN_H = 960, 600
W, H = WIN_W * 2, WIN_H * 2
ICON_Y = 448          # center of each icon, points from the top
APP_X, DROP_X = 186, 774
ICON = 112


def font(size, weight):
    return NSFont.systemFontOfSize_weight_(size, weight)


def shadow():
    s = NSShadow.alloc().init()
    s.setShadowOffset_((0, -1))
    s.setShadowBlurRadius_(16)
    s.setShadowColor_(NSColor.colorWithCalibratedWhite_alpha_(0, 0.8))
    return s


def draw_centered(text, y_from_top, size, weight, alpha):
    para = NSMutableParagraphStyle.alloc().init()
    para.setAlignment_(1)
    attrs = {
        NSFontAttributeName: font(size, weight),
        NSForegroundColorAttributeName: NSColor.colorWithCalibratedWhite_alpha_(1, alpha),
        NSParagraphStyleAttributeName: para,
        NSShadowAttributeName: shadow(),
    }
    rect = NSMakeRect(80, H - y_from_top - size - 8, W - 160, size + 20)
    NSString.stringWithString_(text).drawInRect_withAttributes_(rect, attrs)


def draw_arrow():
    """A curved arrow with one loop, from the Koovu icon to Applications."""
    y = H - ICON_Y * 2
    # Leave Koovu, and let the tip land on the Applications folder.
    x1 = (APP_X + ICON / 2 + 6) * 2
    x2 = (DROP_X - ICON / 2 + 8) * 2
    path = NSBezierPath.bezierPath()
    path.setLineWidth_(22)
    path.setLineCapStyle_(0)
    path.setLineJoinStyle_(1)
    path.moveToPoint_(NSMakePoint(x1, y + 6))
    # Dip, then rise into the loop.
    path.curveToPoint_controlPoint1_controlPoint2_(
        NSMakePoint(x1 + 150, y - 36),
        NSMakePoint(x1 + 36, y + 6),
        NSMakePoint(x1 + 70, y - 48))
    # One loop, like a ribbon turning over itself.
    path.curveToPoint_controlPoint1_controlPoint2_(
        NSMakePoint(x1 + 250, y + 78),
        NSMakePoint(x1 + 150, y + 24),
        NSMakePoint(x1 + 176, y + 86))
    path.curveToPoint_controlPoint1_controlPoint2_(
        NSMakePoint(x1 + 360, y - 8),
        NSMakePoint(x1 + 330, y + 70),
        NSMakePoint(x1 + 392, y + 28))
    path.curveToPoint_controlPoint1_controlPoint2_(
        NSMakePoint(x1 + 300, y - 62),
        NSMakePoint(x1 + 330, y - 40),
        NSMakePoint(x1 + 300, y - 70))
    # Come out of the loop and reach the folder.
    path.curveToPoint_controlPoint1_controlPoint2_(
        NSMakePoint(x2 - 70, y + 10),
        NSMakePoint(x1 + 430, y - 20),
        NSMakePoint(x2 - 220, y + 36))
    path.lineToPoint_(NSMakePoint(x2 - 36, y))
    NSColor.whiteColor().set()
    path.stroke()
    # Head, pointing into the folder.
    head = NSBezierPath.bezierPath()
    head.moveToPoint_(NSMakePoint(x2 - 40, y + 26))
    head.lineToPoint_(NSMakePoint(x2, y - 2))
    head.lineToPoint_(NSMakePoint(x2 - 46, y - 22))
    head.closePath()
    head.fill()


def knocked_out(scene):
    """Turn the pale paper around the head into black. The line work stays.

    Returns the image and how far across the head actually reaches, so the
    empty paper on the right is not part of the picture."""
    src = NSBitmapImageRep.imageRepWithData_(scene.TIFFRepresentation())
    w, h = int(src.pixelsWide()), int(src.pixelsHigh())
    rep = NSBitmapImageRep.alloc().initWithBitmapDataPlanes_pixelsWide_pixelsHigh_bitsPerSample_samplesPerPixel_hasAlpha_isPlanar_colorSpaceName_bytesPerRow_bitsPerPixel_(
        None, w, h, 8, 4, True, False, NSCalibratedRGBColorSpace, 0, 0)
    ctx = NSGraphicsContext.graphicsContextWithBitmapImageRep_(rep)
    NSGraphicsContext.setCurrentContext_(ctx)
    NSColor.blackColor().set()
    NSBezierPath.fillRect_(NSMakeRect(0, 0, w, h))
    scene.drawInRect_fromRect_operation_fraction_(
        NSMakeRect(0, 0, w, h),
        NSMakeRect(0, 0, scene.size().width, scene.size().height),
        NSCompositingOperationSourceOver, 1.0)
    NSGraphicsContext.setCurrentContext_(None)

    bpr = rep.bytesPerRow()
    mv = rep.bitmapData()

    def red(x, y):
        return mv[y * bpr + x * 4]

    wall = bytearray(w * h)
    for y in range(h):
        row = y * w
        for x in range(w):
            r = red(x, y)
            if r < 48:
                wall[row + x] = 1
            elif r > 150:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and red(nx, ny) < 48:
                        wall[row + x] = 1
                        break
    seen = bytearray(w * h)
    stack = []
    for y in range(h):
        i = y * w + (w - 1)
        if not wall[i]:
            seen[i] = 1
            stack.append((w - 1, y))
    while stack:
        x, y = stack.pop()
        i0 = y * bpr + x * 4
        mv[i0] = mv[i0 + 1] = mv[i0 + 2] = 0
        mv[i0 + 3] = 255
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if nx < 0 or ny < 0 or nx >= w or ny >= h:
                continue
            j = ny * w + nx
            if seen[j] or wall[j]:
                continue
            seen[j] = 1
            stack.append((nx, ny))

    right = 0
    for y in range(h):
        for x in range(w - 1, -1, -1):
            if red(x, y) > 40:
                if x > right:
                    right = x
                break
    image = NSImage.alloc().initWithSize_((w, h))
    image.addRepresentation_(rep)
    return image, right + 6


def main():
    if not os.path.exists(SRC):
        sys.exit(f"artwork not found: {SRC}")
    scene = NSImage.alloc().initWithContentsOfFile_(SRC)
    if scene is None:
        sys.exit(f"could not read {SRC}")
    scene, crop_w = knocked_out(scene)

    rep = NSBitmapImageRep.alloc().initWithBitmapDataPlanes_pixelsWide_pixelsHigh_bitsPerSample_samplesPerPixel_hasAlpha_isPlanar_colorSpaceName_bytesPerRow_bitsPerPixel_(
        None, W, H, 8, 4, True, False, NSCalibratedRGBColorSpace, 0, 0)
    ctx = NSGraphicsContext.graphicsContextWithBitmapImageRep_(rep)
    NSGraphicsContext.setCurrentContext_(ctx)

    NSColor.blackColor().set()
    NSBezierPath.fillRect_(NSMakeRect(0, 0, W, H))

    src_h = scene.size().height
    art_h = 580
    art_w = art_h * (crop_w / src_h)
    art_top = 178
    scene.drawInRect_fromRect_operation_fraction_(
        NSMakeRect((W - art_w) / 2, H - art_top - art_h, art_w, art_h),
        NSMakeRect(0, 0, crop_w, src_h),
        NSCompositingOperationSourceOver, 1.0)

    draw_centered("Don't hold it in.", 42, 58, 0.5, 1.0)
    draw_centered("Speak it out. Koovu writes it the way you meant.", 112, 32, 0.32, 0.92)
    draw_arrow()

    rep.setSize_((WIN_W, WIN_H))
    data = rep.representationUsingType_properties_(NSPNGFileType, None)
    if not data or not data.writeToFile_atomically_(OUT, True):
        sys.exit("could not write the background")
    print(f"wrote {OUT} ({W}x{H}px, shown at {WIN_W}x{WIN_H})")


if __name__ == "__main__":
    main()
