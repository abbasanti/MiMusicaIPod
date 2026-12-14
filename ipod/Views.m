#import "App.h"

UIImage *ColorImage(UIColor *color, CGSize size, CGFloat radius) {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [color setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:radius] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGFloat w = floor((size.width - 1) / 2), h = floor((size.height - 1) / 2);
    return radius > 0 ? [image resizableImageWithCapInsets:UIEdgeInsetsMake(h, w, h, w)] : image;
}

UILabel *Label(CGFloat size, BOOL bold, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

UIButton *PinkButton(NSString *title, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:FONDO forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [b setBackgroundImage:ColorImage(ACENTO, CGSizeMake(45, 45), 22) forState:UIControlStateNormal];
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

@implementation SongCell {
    UIView *_cardView;
    UIImageView *_art;
    UILabel *_songTitle, *_subLabel;
}
+ (SongCell *)cellFor:(UITableView *)table {
    return [table dequeueReusableCellWithIdentifier:@"song"] ?:
        [[SongCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"song"];
}
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _cardView = [UIView new];
        _cardView.backgroundColor = TARJETA;
        _cardView.layer.cornerRadius = 16;
        _art = [UIImageView new];
        _art.backgroundColor = BARRA;
        _art.layer.cornerRadius = 6;
        _art.clipsToBounds = YES;
        _songTitle = Label(17, YES, [UIColor whiteColor]);
        _subLabel = Label(12, NO, SUAVE);
        [self.contentView addSubview:_cardView];
        for (UIView *v in [NSArray arrayWithObjects:_art, _songTitle, _subLabel, nil]) [_cardView addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.frame = CGRectInset(self.contentView.bounds, 10, 2);
    CGFloat w = _cardView.bounds.size.width;
    _art.frame = CGRectMake(10, 8, 46, 46);
    _songTitle.frame = CGRectMake(65, 11, w - 75, 22);
    _subLabel.frame = CGRectMake(65, 34, w - 75, 16);
}
- (void)setTitle:(NSString *)title detail:(NSString *)detail cover:(UIImage *)cover {
    _songTitle.text = title;
    _subLabel.text = detail;
    _art.image = cover ?: [UIImage imageNamed:@"note"];
    _art.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
}
@end
