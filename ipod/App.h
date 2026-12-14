#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>

#define RGB(v) [UIColor colorWithRed:(((v) >> 16) & 255) / 255.0 green:(((v) >> 8) & 255) / 255.0 blue:((v) & 255) / 255.0 alpha:1]
#define FONDO RGB(0x610002)
#define TARJETA RGB(0x8F0003)
#define BARRA RGB(0x9F310E)
#define SUAVE RGB(0xFFD9CF)
#define ACENTO RGB(0xFFB4A6)

extern NSString * const LibraryChanged;
extern NSString * const PlayerChanged;
extern NSString * const SyncChanged;

UIImage *ColorImage(UIColor *color, CGSize size, CGFloat radius);
UILabel *Label(CGFloat size, BOOL bold, UIColor *color);
UIButton *PinkButton(NSString *title, id target, SEL action);

/* Biblioteca guardada dentro del iPod. */
@interface Store : NSObject
@property (nonatomic, readonly) NSMutableArray *songs;     // diccionarios: id, title, artist
@property (nonatomic, readonly) NSMutableArray *playlists; // diccionarios: name, ids
+ (Store *)shared;
- (NSString *)audioPath:(NSString *)songId;
- (NSString *)coverPath:(NSString *)songId;
- (UIImage *)cover:(NSString *)songId;
- (NSDictionary *)song:(NSString *)songId;
- (NSArray *)idsOfPlaylist:(NSDictionary *)playlist; // nil = todas
- (void)addSong:(NSDictionary *)song audio:(NSData *)audio cover:(NSData *)cover;
- (void)deleteSong:(NSString *)songId;
- (void)save;
@end

@interface Player : NSObject <AVAudioPlayerDelegate>
@property (nonatomic, readonly) NSString *currentId;
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic) BOOL shuffle;
@property (nonatomic) NSInteger repeatMode; // 0 no, 1 todo, 2 una
@property (nonatomic) NSTimeInterval position;
@property (nonatomic, readonly) NSTimeInterval duration;
+ (Player *)shared;
- (void)play:(NSArray *)ids at:(NSUInteger)index;
- (void)toggle;
- (void)pause;
- (void)resume;
- (void)next;
- (void)previous;
- (void)forget:(NSString *)songId;
@end

/* Pide las canciones a la compu. */
@interface Sync : NSObject
@property (nonatomic, readonly) NSString *status;
+ (Sync *)shared;
- (void)download:(NSString *)url;
- (void)syncAll;
- (void)test;
@end

@interface SongsController : UITableViewController
- (id)initWithPlaylist:(NSMutableDictionary *)playlist;
@end
@interface PlaylistsController : UITableViewController
@end
@interface DownloadController : UIViewController <UITextFieldDelegate>
@end
@interface SettingsController : UIViewController <UITextFieldDelegate>
@end
@interface PlayerController : UIViewController
@end

@interface SongCell : UITableViewCell
+ (SongCell *)cellFor:(UITableView *)table;
- (void)setTitle:(NSString *)title detail:(NSString *)detail cover:(UIImage *)cover;
@end
