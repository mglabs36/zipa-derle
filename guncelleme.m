// Zipa ile yayınlanan uygulamalara derleme sırasında eklenir: yeni sürüm yayınlanınca "Güncelleme var" sorar.
// Info.plist'te ZipaAdres yoksa hiçbir şey yapmaz. Sınıf tanımlamaz, böylece uygulamanın koduyla çakışmaz.
#import <UIKit/UIKit.h>

static NSDate *gSon;
static void goster(NSDictionary *b) {
    UIWindow *w = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive)
            for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow || !w) w = x;
    UIViewController *u = w.rootViewController; while (u.presentedViewController && !u.presentedViewController.isBeingDismissed) u = u.presentedViewController;
    if (!u || [u isKindOfClass:UIAlertController.class]) return;
    NSString *not_ = [b[@"not"] isKindOfClass:NSString.class] ? b[@"not"] : @"", *surum = [b[@"surum"] isKindOfClass:NSString.class] ? b[@"surum"] : @"";
    NSString *m = [NSString stringWithFormat:@"Sürüm %@%@%@\n\nYükle'ye bastıktan sonra ana ekrana dön. Verilerin yerinde kalır.", surum, not_.length ? @"\n" : @"", not_];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Güncelleme var" message:m preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Sonra" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [NSUserDefaults.standardUserDefaults setObject:NSDate.date forKey:@"zipa.sonra"]; }]];
    UIAlertAction *g = [UIAlertAction actionWithTitle:@"Güncelle" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *k = [b[@"kur"] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"itms-services://?action=download-manifest&url=" stringByAppendingString:k]] options:@{} completionHandler:nil];
    }];
    [a addAction:g]; a.preferredAction = g; [u presentViewController:a animated:YES completion:nil];
}
static void denetle(void) {
    NSDictionary *i = NSBundle.mainBundle.infoDictionary; NSString *adres = i[@"ZipaAdres"]; const long long benim = [i[@"ZipaYayin"] longLongValue];
    NSDate *sonra = [NSUserDefaults.standardUserDefaults objectForKey:@"zipa.sonra"];
    if ((gSon && -gSon.timeIntervalSinceNow < 3600) || ([sonra isKindOfClass:NSDate.class] && -sonra.timeIntervalSinceNow < 86400)) return;
    gSon = NSDate.date;
    NSURL *u = [NSURL URLWithString:adres]; if (![u.scheme isEqual:@"https"]) return;
    NSURLRequest *r = [NSURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *y, NSError *h) {
        if (!d || ((NSHTTPURLResponse *)y).statusCode != 200) return;
        NSDictionary *b = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![b isKindOfClass:NSDictionary.class] || ![b[@"yayin"] isKindOfClass:NSNumber.class] || [b[@"yayin"] longLongValue] <= benim) return;
        if (![b[@"kur"] isKindOfClass:NSString.class] || ![b[@"kur"] hasPrefix:@"https://"]) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ goster(b); });
    }] resume];
}
__attribute__((constructor)) static void zipaGuncelleme(void) {
    @autoreleasepool {
        if (!NSBundle.mainBundle.infoDictionary[@"ZipaAdres"] || getenv("ZIPA_GUNCELLEME")) return;
        setenv("ZIPA_GUNCELLEME", "1", 1); // birden fazla kütüphaneye bağlansa da bir kez çalışır
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { denetle(); }];
    }
}
