#import "../Header.h"
#import <UIKit/UIColor+Private.h>
#import <UIKit/UIImage+Private.h>

@interface SBUIFlashlightController : NSObject
+ (instancetype)sharedInstance;
@property (assign) NSUInteger level;
@end

@interface CCUICustomContentModuleBackgroundViewController : UIViewController
- (void)setHeaderTitle:(NSString *)title;
- (void)setHeaderGlyphImage:(UIImage *)image;
- (void)setGlyphImage:(UIImage *)image;
@end

@interface CCUISliderModuleBackgroundViewController : CCUICustomContentModuleBackgroundViewController
@end

@interface CCUIFlashlightBackgroundViewController : CCUISliderModuleBackgroundViewController
@property (nonatomic, assign) NSUInteger amberTorchLevel;
- (void)_updateGlyphForFlashlightLevel:(NSUInteger)level;
- (void)tapFlashlightGlyphView:(id)sender;
@end

@interface CCUIContentModuleContainerViewController : UIViewController
@property (nonatomic, getter=isExpanded) BOOL expanded;
@property (nonatomic, retain) UIViewController *backgroundViewController;
@end

@interface CCUIModuleInstanceManager : NSObject
@end

static NSUInteger amberControllerLevel(void) {
    return ((SBUIFlashlightController *)[%c(SBUIFlashlightController) sharedInstance]).level;
}

static BOOL amberPointInHeader(CGPoint point, UIView *root, UIView *imageView, UIView *titleLabel) {
    if ([imageView isKindOfClass:[UIView class]] && imageView.window) {
        CGRect rect = CGRectInset([imageView convertRect:imageView.bounds toView:root], -12, -12);
        if (CGRectContainsPoint(rect, point)) return YES;
    }
    if ([titleLabel isKindOfClass:[UIView class]] && titleLabel.window) {
        CGRect rect = CGRectInset([titleLabel convertRect:titleLabel.bounds toView:root], -12, -12);
        if (CGRectContainsPoint(rect, point)) return YES;
    }
    return point.y >= 0 && point.y <= 72 && point.x >= 0 && point.x <= CGRectGetWidth(root.bounds);
}

%group SpringBoard_Flashlight

static NSString *getModeLabel(PSAmberMode mode) {
    switch (mode) {
        case PSAmberModeOrange:
            return @"Amber";
        case PSAmberModeBoth:
            return @"All";
        default:
            return @"Default";
    }
}

static NSString *const amberTapName = @"AmberMode";

%hook CCUIFlashlightBackgroundViewController

%property (nonatomic, assign) NSUInteger amberTorchLevel;

%new(v@:@)
- (void)tapFlashlightGlyphView:(id)sender {
    static CFAbsoluteTime lastTap = 0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - lastTap < 0.25) return;
    NSUInteger level = self.amberTorchLevel ?: amberControllerLevel();
    if (!level) return;
    lastTap = now;
    PSAmberMode amberMode = (CFPreferencesGetAppIntegerValue(amberModeKey, kDomain, NULL) + 1) % PSAmberModeCount;
    CFNumberRef numberRef = CFNumberCreate(NULL, kCFNumberSInt32Type, &amberMode);
    CFPreferencesSetAppValue(amberModeKey, numberRef, kDomain);
    CFRelease(numberRef);
    CFPreferencesAppSynchronize(kDomain);
    [self _updateGlyphForFlashlightLevel:level];
}

%new(B@:@@)
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (![gesture.name isEqualToString:amberTapName]) return YES;
    if (!self.amberTorchLevel && !amberControllerLevel()) return NO;
    UIView *imageView = [self valueForKey:@"_headerImageView"];
    UIView *titleLabel = [self valueForKey:@"_headerTitleLabel"];
    return amberPointInHeader([touch locationInView:self.view], self.view, imageView, titleLabel);
}

%new(B@:@@)
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [gesture.name isEqualToString:amberTapName];
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    [self _updateGlyphForFlashlightLevel:self.amberTorchLevel ?: amberControllerLevel()];
}

- (void)_updateGlyphForFlashlightLevel:(NSUInteger)level {
    self.amberTorchLevel = level;
    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    UIImage *image = [UIImage imageNamed:level ? @"FlashlightOn" : @"FlashlightOff" inBundle:bundle];
    UIColor *flatColor;
    PSAmberMode amberMode = CFPreferencesGetAppIntegerValue(amberModeKey, kDomain, NULL);
    if (!level || amberMode == PSAmberModeDefault)
        flatColor = UIColor.whiteColor;
    else
        flatColor = amberMode == PSAmberModeBoth ? [UIColor colorWithRed:1.00 green:0.84 blue:0.59 alpha:1.0] : UIColor.systemOrangeColor;
    UIImage *flatImage = [image _flatImageWithColor:flatColor];
    if ([self respondsToSelector:@selector(setHeaderGlyphImage:)])
        [self setHeaderGlyphImage:flatImage];
    else
        [self setGlyphImage:flatImage];
    UIImageView *imageView = [self valueForKey:@"_headerImageView"];
    imageView.tintColor = flatColor;
    if ([self respondsToSelector:@selector(setHeaderTitle:)]) {
        NSString *headerTitle = level ? [NSString stringWithFormat:@"Mode: %@, Tap to change", getModeLabel(amberMode)] : @"";
        [self setHeaderTitle:headerTitle];
    }
    if (!self.view) return;
    for (UIGestureRecognizer *gesture in self.view.gestureRecognizers) {
        if ([gesture.name isEqualToString:amberTapName]) return;
    }
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapFlashlightGlyphView:)];
    tap.name = amberTapName;
    tap.delegate = (id<UIGestureRecognizerDelegate>)self;
    tap.cancelsTouchesInView = YES;
    self.view.userInteractionEnabled = YES;
    [self.view addGestureRecognizer:tap];
}

%end

%end

static BOOL amberFlashlightHooksReady = NO;

static void amberInitFlashlightHooks(void) {
    if (amberFlashlightHooksReady || !%c(CCUIFlashlightBackgroundViewController)) return;
    amberFlashlightHooksReady = YES;
    %init(SpringBoard_Flashlight);
}

%hook CCUIModuleCollectionViewController

- (void)_populateModuleViewControllers {
    %orig;
    amberInitFlashlightHooks();
}

%end

%hook CCUIModuleInstanceManager

- (id)_instantiateModuleWithMetadata:(id)metadata {
    id result = %orig;
    amberInitFlashlightHooks();
    return result;
}

- (id)_instantiateModuleWithMetadata:(id)metadata uniqueIdentifier:(id)identifier {
    id result = %orig;
    amberInitFlashlightHooks();
    return result;
}

%end

%hook CCUIContentModuleContainerViewController

- (void)_handleTapGestureRecognizer:(UITapGestureRecognizer *)gesture {
    CCUIFlashlightBackgroundViewController *background = (CCUIFlashlightBackgroundViewController *)self.backgroundViewController;
    UIView *root = background.view;
    if (self.expanded && root && [background isKindOfClass:%c(CCUIFlashlightBackgroundViewController)]) {
        if ([background respondsToSelector:@selector(tapFlashlightGlyphView:)]) {
            CGPoint point = [gesture locationInView:root];
            UIView *imageView = [background valueForKey:@"_headerImageView"];
            UIView *titleLabel = [background valueForKey:@"_headerTitleLabel"];
            NSUInteger level = background.amberTorchLevel ?: amberControllerLevel();
            if (level && amberPointInHeader(point, root, imageView, titleLabel)) {
                [background tapFlashlightGlyphView:gesture];
                return;
            }
        }
    }
    %orig;
}

%end

%ctor {
    %init;
}
