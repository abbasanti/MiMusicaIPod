#import "App.h"

NSString * const LibraryChanged = @"LibraryChanged";
NSString * const PlayerChanged = @"PlayerChanged";
NSString * const SyncChanged = @"SyncChanged";

// En iOS 6 estas clases de red están en Foundation, pero el SDK 9.3 las ubica en
// CFNetwork. Se buscan al ejecutar para que la app no dependa del lugar.
#define Connection ((Class)NSClassFromString(@"NSURLConnection"))
#define Request ((Class)NSClassFromString(@"NSURLRequest"))
#define MutableRequest ((Class)NSClassFromString(@"NSMutableURLRequest"))

static void Post(NSString *name) {
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:nil];
}

@implementation Store {
    NSString *_dir;
}
+ (Store *)shared {
    static Store *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [Store new]; });
    return s;
}
- (id)init {
    if ((self = [super init])) {
        NSString *library = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0];
        _dir = [library stringByAppendingPathComponent:@"MiMusica"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_dir withIntermediateDirectories:YES attributes:nil error:NULL];
        NSData *data = [NSData dataWithContentsOfFile:[_dir stringByAppendingPathComponent:@"library.plist"]];
        NSDictionary *root = data ? [NSPropertyListSerialization propertyListWithData:data
            options:NSPropertyListMutableContainers format:NULL error:NULL] : nil;
        _songs = [root objectForKey:@"songs"] ?: [NSMutableArray array];
        _playlists = [root objectForKey:@"playlists"] ?: [NSMutableArray array];
    }
    return self;
}
- (void)save {
    NSDictionary *root = [NSDictionary dictionaryWithObjectsAndKeys:_songs, @"songs", _playlists, @"playlists", nil];
    [root writeToFile:[_dir stringByAppendingPathComponent:@"library.plist"] atomically:YES];
    Post(LibraryChanged);
}
- (NSString *)audioPath:(NSString *)songId {
    return [_dir stringByAppendingPathComponent:[songId stringByAppendingPathExtension:@"m4a"]];
}
- (NSString *)coverPath:(NSString *)songId {
    return [_dir stringByAppendingPathComponent:[songId stringByAppendingPathExtension:@"jpg"]];
}
- (UIImage *)cover:(NSString *)songId {
    return songId ? [UIImage imageWithContentsOfFile:[self coverPath:songId]] : nil;
}
- (NSDictionary *)song:(NSString *)songId {
    for (NSDictionary *s in _songs) if ([[s objectForKey:@"id"] isEqual:songId]) return s;
    return nil;
}
- (NSArray *)idsOfPlaylist:(NSDictionary *)playlist {
    return playlist ? [[playlist objectForKey:@"ids"] copy] : [_songs valueForKey:@"id"];
}
- (void)addSong:(NSDictionary *)song audio:(NSData *)audio cover:(NSData *)cover {
    NSString *songId = [song objectForKey:@"id"];
    if (![audio writeToFile:[self audioPath:songId] atomically:YES]) return;
    [cover writeToFile:[self coverPath:songId] atomically:YES];
    NSDictionary *old = [self song:songId];
    if (old) [_songs removeObject:old];
    [_songs addObject:[song mutableCopy]];
    [self save];
}
- (void)deleteSong:(NSString *)songId {
    [[Player shared] forget:songId];
    [[NSFileManager defaultManager] removeItemAtPath:[self audioPath:songId] error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:[self coverPath:songId] error:NULL];
    NSDictionary *song = [self song:songId];
    if (song) [_songs removeObject:song];
    for (NSDictionary *p in _playlists) [[p objectForKey:@"ids"] removeObject:songId];
    [self save];
}
@end

@implementation Player {
    AVAudioPlayer *_audio;
    NSArray *_queue;
    NSMutableArray *_order;
    NSUInteger _index;
}
+ (Player *)shared {
    static Player *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ p = [Player new]; p.repeatMode = 1; });
    return p;
}
- (BOOL)playing { return _audio.playing; }
- (NSTimeInterval)position { return _audio.currentTime; }
- (NSTimeInterval)duration { return _audio.duration; }
- (void)setPosition:(NSTimeInterval)position {
    _audio.currentTime = position;
    [self announce];
}
- (void)setRepeatMode:(NSInteger)mode {
    _repeatMode = mode;
    Post(PlayerChanged);
}
- (void)reorder:(NSString *)first {
    _order = [_queue mutableCopy];
    if (_shuffle) {
        for (NSUInteger i = _order.count; i > 1; i--)
            [_order exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
        if (first) {
            [_order removeObject:first];
            [_order insertObject:first atIndex:0];
        }
    }
    _index = first ? [_order indexOfObject:first] : 0;
    if (_index == NSNotFound) _index = 0;
}
- (void)setShuffle:(BOOL)shuffle {
    _shuffle = shuffle;
    if (_queue) [self reorder:_currentId];
    Post(PlayerChanged);
}
- (void)play:(NSArray *)ids at:(NSUInteger)index {
    if (index >= ids.count) return;
    _queue = [ids copy];
    [self reorder:[ids objectAtIndex:index]];
    [self load];
}
- (void)load {
    _currentId = [_order objectAtIndex:_index];
    NSURL *url = [NSURL fileURLWithPath:[[Store shared] audioPath:_currentId]];
    _audio = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:NULL];
    _audio.delegate = self;
    [_audio play];
    [self announce];
}
- (void)announce {
    NSDictionary *song = [[Store shared] song:_currentId];
    NSMutableDictionary *info = nil;
    if (song) {
        info = [NSMutableDictionary dictionaryWithObjectsAndKeys:
            [song objectForKey:@"title"], MPMediaItemPropertyTitle,
            [song objectForKey:@"artist"], MPMediaItemPropertyArtist,
            [NSNumber numberWithDouble:_audio.duration], MPMediaItemPropertyPlaybackDuration,
            [NSNumber numberWithDouble:_audio.currentTime], MPNowPlayingInfoPropertyElapsedPlaybackTime,
            [NSNumber numberWithDouble:_audio.playing ? 1 : 0], MPNowPlayingInfoPropertyPlaybackRate, nil];
        UIImage *cover = [[Store shared] cover:_currentId];
        if (cover) [info setObject:[[MPMediaItemArtwork alloc] initWithImage:cover] forKey:MPMediaItemPropertyArtwork];
    }
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
    Post(PlayerChanged);
}
- (void)toggle { if (_audio.playing) [self pause]; else [self resume]; }
- (void)pause { [_audio pause]; [self announce]; }
- (void)resume { [_audio play]; [self announce]; }
- (void)next {
    if (!_order.count) return;
    _index = (_index + 1) % _order.count;
    [self load];
}
- (void)previous {
    if (!_order.count) return;
    if (_audio.currentTime > 3) {
        self.position = 0;
        return;
    }
    _index = (_index + _order.count - 1) % _order.count;
    [self load];
}
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (_repeatMode == 2) [self load];
    else if (_repeatMode == 1 || _index + 1 < _order.count) [self next];
    else [self announce];
}
- (void)forget:(NSString *)songId {
    NSMutableArray *queue = [_queue mutableCopy];
    [queue removeObject:songId];
    _queue = queue;
    NSUInteger at = [_order indexOfObject:songId];
    if (at == NSNotFound) return;
    [_order removeObjectAtIndex:at];
    if (at < _index) _index--;
    if ([songId isEqual:_currentId]) {
        [_audio stop];
        _audio = nil;
        _currentId = nil;
        _index = 0;
        [self announce];
    }
}
@end

@implementation Sync {
    BOOL _busy;
    UIBackgroundTaskIdentifier _task;
    NSMutableArray *_failures;
}
+ (Sync *)shared {
    static Sync *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [Sync new]; });
    return s;
}
- (void)say:(NSString *)text {
    _status = text;
    Post(SyncChanged);
}
- (BOOL)start {
    if (_busy) return NO;
    _busy = YES;
    _task = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:nil];
    return YES;
}
- (void)finish:(NSString *)text {
    _busy = NO;
    [self say:text];
    [[UIApplication sharedApplication] endBackgroundTask:_task];
}
/* GET (o POST si hay cuerpo) a la compu. Si algo falla termina la tarea con el motivo. */
- (void)request:(NSString *)path query:(NSString *)query body:(NSString *)body then:(void (^)(NSData *data))then {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *address = [d stringForKey:@"address"], *code = [d stringForKey:@"code"];
    NSString *text = [NSString stringWithFormat:@"http://%@:8765/%@?code=%@%@", address, path, code, query ?: @""];
    NSURL *url = [NSURL URLWithString:[text stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding]];
    if (!address.length || !code.length || !url) {
        [self finish:@"Completá la dirección y el código en Ajustes"];
        return;
    }
    NSMutableURLRequest *r = [MutableRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringCacheData timeoutInterval:60];
    if (body) {
        r.HTTPMethod = @"POST";
        r.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
    }
    [Connection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue]
                           completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)response statusCode];
        if (status == 200) then(data);
        else if (status == 403) [self finish:@"El código no es correcto"];
        else if (status == 400) [self finish:@"Ese no es un link de YouTube"];
        else [self finish:@"No se pudo conectar con la compu. ¿Está abierta la app y en la misma red?"];
    }];
}
- (id)json:(NSData *)data {
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
}
- (void)fetch:(NSDictionary *)song then:(void (^)(void))then {
    NSString *songId = [song objectForKey:@"id"];
    NSString *title = [song objectForKey:@"title"] ?: @"?";
    [self say:[NSString stringWithFormat:@"Pasando: %@", title]];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSURL *audioURL = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:8765/audio/%@?code=%@",
        [d stringForKey:@"address"], songId, [d stringForKey:@"code"]]];
    if (!audioURL) { [_failures addObject:title]; then(); return; }
    // Convertir una canción en el celular puede tardar: se espera hasta 3 minutos.
    NSMutableURLRequest *r = [MutableRequest requestWithURL:audioURL cachePolicy:NSURLRequestReloadIgnoringCacheData timeoutInterval:180];
    [Connection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue]
                      completionHandler:^(NSURLResponse *response, NSData *audio, NSError *error) {
        if ([(NSHTTPURLResponse *)response statusCode] != 200 || !audio.length) {
            // Esta canción falló: se anota y se sigue con las demás.
            [_failures addObject:title];
            then();
            return;
        }
        // La portada es opcional: si no está, se guarda igual.
        NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:8765/cover/%@?code=%@",
            [d stringForKey:@"address"], songId, [d stringForKey:@"code"]]];
        [Connection sendAsynchronousRequest:[Request requestWithURL:url] queue:[NSOperationQueue mainQueue]
                          completionHandler:^(NSURLResponse *cresponse, NSData *cover, NSError *cerror) {
            BOOL ok = [(NSHTTPURLResponse *)cresponse statusCode] == 200;
            [[Store shared] addSong:song audio:audio cover:ok ? cover : nil];
            then();
        }];
    }];
}
- (void)poll:(NSString *)job {
    [self request:@"job" query:[@"&id=" stringByAppendingString:job] body:nil then:^(NSData *data) {
        NSDictionary *info = [self json:data];
        NSString *state = [info objectForKey:@"state"];
        if ([state isEqual:@"done"]) {
            NSDictionary *song = [info objectForKey:@"song"];
            [self fetch:song then:^{
                [self finish:_failures.count ? @"No se pudo traer la canción desde la compu"
                    : [@"Guardada: " stringByAppendingString:[song objectForKey:@"title"]]];
            }];
        } else if ([state isEqual:@"error"]) {
            [self finish:[NSString stringWithFormat:@"Error: %@", [info objectForKey:@"message"]]];
        } else {
            [self say:[NSString stringWithFormat:@"La compu está descargando… %@%%", [info objectForKey:@"progress"]]];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self poll:job];
            });
        }
    }];
}
- (void)download:(NSString *)url {
    if (![self start]) return;
    _failures = [NSMutableArray array];
    [self say:@"Pidiendo la canción a la compu…"];
    [self request:@"download" query:nil body:url then:^(NSData *data) {
        [self poll:[[self json:data] objectForKey:@"job"]];
    }];
}
- (void)fetchNext:(NSMutableArray *)missing total:(NSUInteger)total {
    if (!missing.count) {
        [self syncPlaylistsThen:^(NSUInteger lists) {
            NSUInteger ok = total - MIN(total, _failures.count);
            NSString *text;
            if (!total && !lists) text = @"Ya tenés todo lo que tiene la otra app";
            else text = [NSString stringWithFormat:@"Listo: %lu canciones y %lu playlists nuevas",
                (unsigned long)ok, (unsigned long)lists];
            if (_failures.count) {
                text = [text stringByAppendingFormat:@". No se pudieron pasar %lu: %@",
                    (unsigned long)_failures.count, [_failures componentsJoinedByString:@", "]];
            }
            [self finish:text];
        }];
        return;
    }
    NSDictionary *song = [missing objectAtIndex:0];
    [missing removeObjectAtIndex:0];
    [self fetch:song then:^{ [self fetchNext:missing total:total]; }];
}
/* Las playlists son opcionales: la app de la compu no las manda (responde 404) y se sigue sin ellas. */
- (void)syncPlaylistsThen:(void (^)(NSUInteger lists))then {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:8765/playlists?code=%@",
        [d stringForKey:@"address"], [d stringForKey:@"code"]]];
    if (!url) {
        then(0);
        return;
    }
    [Connection sendAsynchronousRequest:[Request requestWithURL:url] queue:[NSOperationQueue mainQueue]
                      completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        id lists = ([(NSHTTPURLResponse *)response statusCode] == 200 && data) ? [self json:data] : nil;
        if (![lists isKindOfClass:[NSArray class]]) {
            then(0);
            return;
        }
        Store *store = [Store shared];
        NSUInteger created = 0;
        for (NSDictionary *item in lists) {
            NSString *name = [item objectForKey:@"name"];
            NSArray *ids = [item objectForKey:@"ids"];
            if (![name isKindOfClass:[NSString class]] || !name.length || ![ids isKindOfClass:[NSArray class]]) continue;
            NSMutableDictionary *target = nil;
            for (NSMutableDictionary *p in store.playlists) if ([[p objectForKey:@"name"] isEqual:name]) target = p;
            if (!target) {
                target = [NSMutableDictionary dictionaryWithObjectsAndKeys:name, @"name", [NSMutableArray array], @"ids", nil];
                [store.playlists addObject:target];
                created++;
            }
            NSMutableArray *mine = [target objectForKey:@"ids"];
            for (NSString *songId in ids)
                if ([songId isKindOfClass:[NSString class]] && [store song:songId] && ![mine containsObject:songId])
                    [mine addObject:songId];
        }
        [store save];
        then(created);
    }];
}
- (void)syncAll {
    if (![self start]) return;
    _failures = [NSMutableArray array];
    [self say:@"Buscando canciones en la compu…"];
    [self request:@"songs" query:nil body:nil then:^(NSData *data) {
        NSMutableArray *missing = [NSMutableArray array];
        for (NSDictionary *s in [self json:data])
            if (![[Store shared] song:[s objectForKey:@"id"]]) [missing addObject:s];
        [self fetchNext:missing total:missing.count];
    }];
}
- (void)test {
    if (![self start]) return;
    [self say:@"Probando…"];
    [self request:@"songs" query:nil body:nil then:^(NSData *data) { [self finish:@"Conectado con la compu"]; }];
}
@end
