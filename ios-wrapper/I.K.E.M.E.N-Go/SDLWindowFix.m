//
//  SDLWindowFix.m
//  I.K.E.M.E.N-Go
//
//  Created by Jesuszilla on 8/28/26.
//

#import <UIKit/UIKit.h>
#import "SDLWindowFix.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <SDL2/SDL.h>
#import <SDL2/SDL_metal.h>
#import <SDL2/SDL_syswm.h>

static __weak UIWindow *sSDLWindow = nil;

UIWindow *IkemenGetSDLWindow(void) {
    return sSDLWindow;
}

static UIInterfaceOrientationMask sLockedMask = UIInterfaceOrientationMaskAll;
static BOOL sLocked = NO;

BOOL IkemenOrientationIsLocked(void) {
    return sLocked;
}
UIInterfaceOrientationMask IkemenLockedOrientationMask(void) {
    return sLockedMask;
}

@implementation MetalContainerView
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.metalLayer) {
        return;
    }
    CGSize boundsSize = self.bounds.size;
    if (boundsSize.width <= 0 || boundsSize.height <= 0) {
        // Bounds haven't resolved yet (pre-first-layout). Skip rather than
        // feed CAMetalLayer a zero-sized drawable, which can hang MoltenVK.
        return;
    }
    CGFloat scale = self.window.screen.nativeScale ?: [UIScreen mainScreen].nativeScale;
    CGSize newDrawableSize = CGSizeMake(boundsSize.width * scale, boundsSize.height * scale);
    NSLog(@"[MetalContainer] layoutSubviews: bounds=%@ scale=%.1f newDrawableSize=%@ oldDrawableSize=%@",
          NSStringFromCGSize(boundsSize), scale,
          NSStringFromCGSize(newDrawableSize), NSStringFromCGSize(self.metalLayer.drawableSize));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.metalLayer.frame = self.bounds;
    self.metalLayer.contentsScale = scale;
    self.metalLayer.drawableSize = newDrawableSize;
    [CATransaction commit];
}
@end

// The inner screen of a fold-open phone (iPhone Duo): a phone screen that is nearly square and wide. The outer
// screen has much the same shape but is far narrower, so the short side decides. Tablets are left alone.
BOOL IkemenIsFoldScreen(void) {
    if ([UIDevice currentDevice].userInterfaceIdiom != UIUserInterfaceIdiomPhone) {
        return NO;
    }
    UIScreen *screen = nil;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) {
            screen = ((UIWindowScene *)s).screen;
            break;
        }
    }
    if (screen == nil) {
        screen = [UIScreen mainScreen];
    }
    CGSize n = screen.nativeBounds.size;
    CGFloat sc = screen.nativeScale > 0 ? screen.nativeScale : 1.0;
    CGFloat shortSide = MIN(n.width, n.height) / sc, longSide = MAX(n.width, n.height) / sc;
    return shortSide >= 520.0 && longSide < shortSide * 1.6;
}

void IkemenLockOrientationToCurrent(void) {
    if (sLocked) {
        return;
    }
    UIInterfaceOrientation current = UIInterfaceOrientationLandscapeRight;
    BOOL tall = NO;
    for (UIWindowScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) {
            current = s.effectiveGeometry.interfaceOrientation;
            CGSize b = s.coordinateSpace.bounds.size;
            tall = b.height > b.width;
            break;
        }
    }
    // A fold-open phone held tall (hinge across the middle) is the one case that opens upright: the picture
    // takes the top half of the screen and the stick and buttons the bottom half.
    if (IkemenIsFoldScreen() && (tall || UIInterfaceOrientationIsPortrait(current))) {
        sLockedMask = UIInterfaceOrientationMaskPortrait;
        sLocked = YES;
        IkemenEnforceLockedOrientation();
        return;
    }
    // Fist of Retribution: the game always opens in landscape (controls either side of the picture), whichever
    // way the phone is held and whether or not the rotation lock is on. Held on its other side, it opens that way up.
    switch (current) {
        case UIInterfaceOrientationLandscapeLeft:
            sLockedMask = UIInterfaceOrientationMaskLandscapeLeft;
            break;
        default:
            sLockedMask = UIInterfaceOrientationMaskLandscapeRight;
            break;
    }
    sLocked = YES;
    IkemenEnforceLockedOrientation();
}

void IkemenEnforceLockedOrientation(void) {
    if (!sLocked) return;
    if (@available(iOS 16.0, *)) {
        for (UIWindowScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) {
                UIWindowSceneGeometryPreferencesIOS *pref =
                    [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:sLockedMask];
                [s requestGeometryUpdateWithPreferences:pref errorHandler:^(NSError *error) {
                    NSLog(@"[GeometryEnforce] error=%@", error);
                }];
                break;
            }
        }
    }
}

void IkemenAttachMetalLayer(uint32_t sdlWindowID) {
    NSLog(@"[SDLFix] IkemenAttachMetalLayer called, id=%u\n", sdlWindowID);

    SDL_Window *window = SDL_GetWindowFromID(sdlWindowID);
    if (!window) {
        NSLog(@"[SDLFix] SDL_GetWindowFromID returned NULL\n");
        return;
    }

    SDL_SysWMinfo wmInfo;
    SDL_VERSION(&wmInfo.version);
    if (!SDL_GetWindowWMInfo(window, &wmInfo)) {
        NSLog(@"[SDLFix] SDL_GetWindowWMInfo failed: %s\n", SDL_GetError());
        return;
    }

    UIWindow *sdlUIWindow = wmInfo.info.uikit.window;
    if (!sdlUIWindow) {
        NSLog(@"[SDLFix] wmInfo.info.uikit.window is nil\n");
        return;
    }
    sSDLWindow = sdlUIWindow;

    UIView *sdlContentView = sdlUIWindow.rootViewController.view;
    if (![sdlContentView.layer isKindOfClass:[CAMetalLayer class]]) {
        NSLog(@"[SDLFix] SDL content view's layer is not a CAMetalLayer (class=%s)\n",
                object_getClassName(sdlContentView.layer));
        return;
    }
    CAMetalLayer *ml = (CAMetalLayer *)sdlContentView.layer;

    UIWindow *hostWindow = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w != sdlUIWindow && w.rootViewController != nil) {
            hostWindow = w;
            break;
        }
    }
    if (!hostWindow) {
        NSLog(@"[SDLFix] no host window found\n");
        return;
    }
    
    [hostWindow makeKeyAndVisible];

    UIView *hostView = hostWindow.rootViewController.view;
    ml.contentsScale = hostWindow.windowScene.screen.nativeScale;
    
    MetalContainerView *metalHostView = [[MetalContainerView alloc] initWithFrame:hostView.bounds];
//    metalHostView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    metalHostView.translatesAutoresizingMaskIntoConstraints = NO;
    metalHostView.userInteractionEnabled = NO;
    
    [ml removeFromSuperlayer];
    [metalHostView.layer addSublayer:ml];
    metalHostView.metalLayer = ml;
    ml.frame = hostView.bounds;
    [hostView insertSubview:metalHostView atIndex:0];
    [NSLayoutConstraint activateConstraints:@[
        [metalHostView.topAnchor constraintEqualToAnchor:hostView.topAnchor],
        [metalHostView.bottomAnchor constraintEqualToAnchor:hostView.bottomAnchor],
        [metalHostView.leadingAnchor constraintEqualToAnchor:hostView.leadingAnchor],
        [metalHostView.trailingAnchor constraintEqualToAnchor:hostView.trailingAnchor]
    ]];
}
