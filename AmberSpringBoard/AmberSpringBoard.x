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
@end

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

static NSUInteger amberControllerLevel(void) {
    return ((SBUIFlashlightController *)[%c(SBUIFlashlightController) sharedInstance]).level;
}

static BOOL amberTouchHitsView(UITouch *touch, UIView *view, UIView *root) {
    if (![view isKindOfClass:[UIView class]] || !view.window) return NO;
    CGRect rect = CGRectInset([view convertRect:view.bounds toView:root], -12, -12);
    return CGRectContainsPoint(rect, [touch locationInView:root]);
}

%hook CCUIFlashlightBackgroundViewController

%property (nonatomic, assign) NSUInteger amberTorchLevel;

%new(v@:@)
- (void)tapFlashlightGlyphView:(id)sender {
    NSUInteger level = self.amberTorchLevel ?: amberControllerLevel();
    if (!level) return;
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
    if (amberTouchHitsView(touch, imageView, self.view) || amberTouchHitsView(touch, titleLabel, self.view))
        return YES;
    if (imageView || titleLabel) return NO;
    return [touch locationInView:self.view].y <= 72;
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

%hook CCUIModuleCollectionViewController

- (void)_populateModuleViewControllers {
    %orig;
    %init(SpringBoard_Flashlight);
}

%end

%ctor {
    %init;
}
