#import <AppKit/AppKit.h>

void leech_set_dock_icon(void) {
    // The .app already has a multi-resolution icon. The standalone command has no resources.
    if ([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleIconFile"]) return;

    static const unsigned char svg[] = {
        #embed "Leech.svg"
    };
    @autoreleasepool {
        NSData *data = [NSData dataWithBytes:svg length:sizeof(svg)];
        NSImage *icon = [[NSImage alloc] initWithData:data];
        if (icon) NSApp.applicationIconImage = icon;
    }
}
