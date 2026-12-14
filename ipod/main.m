#import "App.h"

@interface AppWindow : UIWindow
@end
@implementation AppWindow
- (BOOL)canBecomeFirstResponder { return YES; }
// Botones de los auriculares y de la pantalla bloqueada.
- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    Player *p = [Player shared];
    switch (event.subtype) {
        case UIEventSubtypeRemoteControlPlay: [p resume]; break;
        case UIEventSubtypeRemoteControlPause: [p pause]; break;
        case UIEventSubtypeRemoteControlTogglePlayPause: [p toggle]; break;
        case UIEventSubtypeRemoteControlNextTrack: [p next]; break;
        case UIEventSubtypeRemoteControlPreviousTrack: [p previous]; break;
        default: break;
    }
}
@end

/* Pestañas con una barra de "sonando ahora" encima. */
@interface Tabs : UITabBarController
@end
@implementation Tabs {
    UIButton *_mini, *_playButton;
    UIImageView *_art;
    UILabel *_songTitle, *_songArtist;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _mini = [UIButton buttonWithType:UIButtonTypeCustom];
    [_mini setBackgroundImage:ColorImage(TARJETA, CGSizeMake(41, 41), 14) forState:UIControlStateNormal];
    [_mini addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    _art = [[UIImageView alloc] initWithFrame:CGRectMake(6, 5, 42, 42)];
    _art.layer.cornerRadius = 6;
    _art.clipsToBounds = YES;
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _songTitle = Label(15, YES, [UIColor whiteColor]);
    _songTitle.frame = CGRectMake(56, 7, 190, 20);
    _songArtist = Label(12, NO, SUAVE);
    _songArtist.frame = CGRectMake(56, 27, 190, 18);
    _playButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _playButton.frame = CGRectMake(254, 2, 48, 48);
    [_playButton addTarget:[Player shared] action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in [NSArray arrayWithObjects:_art, _songTitle, _songArtist, _playButton, nil]) [_mini addSubview:v];
    [self.view addSubview:_mini];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:PlayerChanged object:nil];
    [self update];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    _mini.frame = CGRectMake(8, b.size.height - self.tabBar.bounds.size.height - 56, b.size.width - 16, 52);
    [self.view bringSubviewToFront:_mini];
}
- (void)update {
    Player *p = [Player shared];
    NSDictionary *song = [[Store shared] song:p.currentId];
    _mini.hidden = song == nil;
    _songTitle.text = [song objectForKey:@"title"];
    _songArtist.text = [song objectForKey:@"artist"];
    _art.image = [[Store shared] cover:p.currentId] ?: [UIImage imageNamed:@"note"];
    [_playButton setImage:[UIImage imageNamed:p.playing ? @"pause" : @"play"] forState:UIControlStateNormal];
    // Deja lugar para que la barra no tape la última canción.
    for (UINavigationController *nav in self.viewControllers) {
        for (UIViewController *c in nav.viewControllers) {
            if ([c isKindOfClass:[UITableViewController class]]) {
                UITableView *t = [(UITableViewController *)c tableView];
                t.contentInset = UIEdgeInsetsMake(0, 0, song ? 60 : 0, 0);
            }
        }
    }
}
- (void)open {
    [self presentViewController:[PlayerController new] animated:YES completion:nil];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (UINavigationController *)tab:(UIViewController *)c title:(NSString *)title icon:(NSString *)icon {
    c.title = title;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:c];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:nil tag:0];
    [nav.tabBarItem setFinishedSelectedImage:[UIImage imageNamed:[icon stringByAppendingString:@"_on"]]
                 withFinishedUnselectedImage:[UIImage imageNamed:icon]];
    return nav;
}
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:NULL];
    [[AVAudioSession sharedInstance] setActive:YES error:NULL];

    [[UINavigationBar appearance] setBackgroundImage:ColorImage(FONDO, CGSizeMake(1, 1), 0) forBarMetrics:UIBarMetricsDefault];
    [[UIBarButtonItem appearance] setTintColor:BARRA];
    [[UITabBar appearance] setBackgroundImage:ColorImage(BARRA, CGSizeMake(1, 49), 0)];
    [[UITabBar appearance] setSelectionIndicatorImage:ColorImage(FONDO, CGSizeMake(57, 45), 14)];

    Tabs *tabs = [Tabs new];
    tabs.viewControllers = [NSArray arrayWithObjects:
        [self tab:[[SongsController alloc] initWithPlaylist:nil] title:@"Canciones" icon:@"tab_songs"],
        [self tab:[PlaylistsController new] title:@"Playlists" icon:@"tab_lists"],
        [self tab:[DownloadController new] title:@"Descargar" icon:@"tab_download"],
        [self tab:[SettingsController new] title:@"Ajustes" icon:@"tab_settings"], nil];
    self.window = [[AppWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
    [application beginReceivingRemoteControlEvents];
    [self.window becomeFirstResponder];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
