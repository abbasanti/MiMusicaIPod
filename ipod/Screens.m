#import "App.h"

static UITextField *Field(NSString *placeholder, CGFloat y, id delegate) {
    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(20, y, 280, 40)];
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.placeholder = placeholder;
    f.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.returnKeyType = UIReturnKeyDone;
    f.delegate = delegate;
    return f;
}

static UILabel *Status(CGFloat y) {
    UILabel *l = Label(14, NO, SUAVE);
    l.frame = CGRectMake(20, y, 280, 60);
    l.numberOfLines = 3;
    l.textAlignment = NSTextAlignmentCenter;
    return l;
}

@implementation DownloadController {
    UITextField *_link;
    UILabel *_status;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = FONDO;
    _link = Field(@"Pegá el link de YouTube", 20, self);
    _link.keyboardType = UIKeyboardTypeURL;
    _link.clearButtonMode = UITextFieldViewModeAlways;
    UIButton *download = PinkButton(@"Descargar canción", self, @selector(download));
    download.frame = CGRectMake(20, 74, 280, 45);
    UIButton *sync = PinkButton(@"Traer canciones de la compu", [Sync shared], @selector(syncAll));
    sync.frame = CGRectMake(20, 130, 280, 45);
    _status = Status(190);
    for (UIView *v in [NSArray arrayWithObjects:_link, download, sync, _status, nil]) [self.view addSubview:v];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:SyncChanged object:nil];
    [self update];
}
- (void)update { _status.text = [Sync shared].status; }
- (void)download {
    [_link resignFirstResponder];
    if (!_link.text.length) return;
    [[Sync shared] download:_link.text];
}
- (BOOL)textFieldShouldReturn:(UITextField *)f {
    [f resignFirstResponder];
    return YES;
}
@end

@implementation SettingsController {
    UITextField *_address, *_code;
    UILabel *_status;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = FONDO;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    _address = Field(@"Dirección de la compu (192.168…)", 20, self);
    _address.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    _address.text = [d stringForKey:@"address"];
    _code = Field(@"Código de 6 números", 70, self);
    _code.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    _code.text = [d stringForKey:@"code"];
    UIButton *test = PinkButton(@"Probar conexión", self, @selector(test));
    test.frame = CGRectMake(20, 124, 280, 45);
    _status = Status(180);
    for (UIView *v in [NSArray arrayWithObjects:_address, _code, test, _status, nil]) [self.view addSubview:v];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:SyncChanged object:nil];
}
- (void)update { _status.text = [Sync shared].status; }
- (void)store {
    NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:[_address.text stringByTrimmingCharactersInSet:spaces] forKey:@"address"];
    [d setObject:[_code.text stringByTrimmingCharactersInSet:spaces] forKey:@"code"];
    [d synchronize];
}
- (void)textFieldDidEndEditing:(UITextField *)f { [self store]; }
- (BOOL)textFieldShouldReturn:(UITextField *)f {
    [f resignFirstResponder];
    return YES;
}
- (void)test {
    [self.view endEditing:YES];
    [self store];
    [[Sync shared] test];
}
@end

@implementation PlayerController {
    UIImageView *_art;
    UILabel *_songTitle, *_songArtist, *_elapsed, *_total;
    UISlider *_slider;
    UIButton *_playButton, *_shuffle, *_repeat;
    NSTimer *_timer;
}
- (UIButton *)button:(NSString *)icon x:(CGFloat)x in:(UIView *)bar target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(x - 26, 9, 52, 52);
    [b setImage:[UIImage imageNamed:icon] forState:UIControlStateNormal];
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:b];
    return b;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = FONDO;
    CGFloat h = [UIScreen mainScreen].applicationFrame.size.height;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.frame = CGRectMake(8, 4, 48, 40);
    [close setImage:[UIImage imageNamed:@"down"] forState:UIControlStateNormal];
    [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

    CGFloat side = 210;
    _art = [[UIImageView alloc] initWithFrame:CGRectMake((320 - side) / 2, (h - side - 200) / 2, side, side)];
    _art.backgroundColor = BARRA;
    _art.layer.cornerRadius = 30;
    _art.clipsToBounds = YES;
    _songTitle = Label(22, YES, [UIColor whiteColor]);
    _songTitle.frame = CGRectMake(20, h - 208, 280, 28);
    _songArtist = Label(14, NO, SUAVE);
    _songArtist.frame = CGRectMake(20, h - 178, 280, 20);
    _songTitle.textAlignment = _songArtist.textAlignment = NSTextAlignmentCenter;
    _elapsed = Label(11, NO, [UIColor whiteColor]);
    _elapsed.frame = CGRectMake(20, h - 148, 60, 14);
    _total = Label(11, NO, [UIColor whiteColor]);
    _total.frame = CGRectMake(240, h - 148, 60, 14);
    _total.textAlignment = NSTextAlignmentRight;
    _slider = [[UISlider alloc] initWithFrame:CGRectMake(18, h - 132, 284, 28)];
    _slider.minimumTrackTintColor = ACENTO;
    _slider.maximumTrackTintColor = TARJETA;
    [_slider addTarget:self action:@selector(seek) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];

    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(12, h - 90, 296, 70)];
    bar.backgroundColor = TARJETA;
    bar.layer.cornerRadius = 18;
    Player *p = [Player shared];
    _shuffle = [self button:@"shuffle" x:32 in:bar target:self action:@selector(toggleShuffle)];
    [self button:@"prev" x:88 in:bar target:p action:@selector(previous)];
    _playButton = [self button:@"pause" x:148 in:bar target:p action:@selector(toggle)];
    [self button:@"next" x:208 in:bar target:p action:@selector(next)];
    _repeat = [self button:@"repeat" x:264 in:bar target:self action:@selector(toggleRepeat)];

    for (UIView *v in [NSArray arrayWithObjects:close, _art, _songTitle, _songArtist, _elapsed, _total, _slider, bar, nil])
        [self.view addSubview:v];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:PlayerChanged object:nil];
    [self update];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)seek { [Player shared].position = _slider.value; }
- (void)toggleShuffle { [Player shared].shuffle = ![Player shared].shuffle; }
- (void)toggleRepeat { [Player shared].repeatMode = ([Player shared].repeatMode + 1) % 3; }
- (NSString *)time:(NSTimeInterval)t {
    return [NSString stringWithFormat:@"%d:%02d", (int)t / 60, (int)t % 60];
}
- (void)tick {
    Player *p = [Player shared];
    _slider.maximumValue = p.duration;
    if (!_slider.tracking) _slider.value = p.position;
    _elapsed.text = [self time:_slider.value];
    _total.text = [self time:p.duration];
}
- (void)update {
    Player *p = [Player shared];
    NSDictionary *song = [[Store shared] song:p.currentId];
    UIImage *cover = [[Store shared] cover:p.currentId];
    _art.image = cover ?: [UIImage imageNamed:@"note"];
    _art.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _songTitle.text = [song objectForKey:@"title"];
    _songArtist.text = [song objectForKey:@"artist"];
    [_playButton setImage:[UIImage imageNamed:p.playing ? @"pause" : @"play"] forState:UIControlStateNormal];
    [_repeat setImage:[UIImage imageNamed:p.repeatMode == 2 ? @"repeat1" : @"repeat"] forState:UIControlStateNormal];
    _shuffle.alpha = p.shuffle ? 1 : 0.4;
    _repeat.alpha = p.repeatMode ? 1 : 0.4;
    [self tick];
}
@end
