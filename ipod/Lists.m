#import "App.h"

static void StyleTable(UITableView *t) {
    t.backgroundColor = FONDO;
    t.separatorStyle = UITableViewCellSeparatorStyleNone;
    t.rowHeight = 66;
}

static void AskName(id delegate, NSString *title, NSInteger tag, NSString *initial) {
    UIAlertView *a = [[UIAlertView alloc] initWithTitle:title message:nil delegate:delegate
                                      cancelButtonTitle:@"Cancelar" otherButtonTitles:@"Aceptar", nil];
    a.alertViewStyle = UIAlertViewStylePlainTextInput;
    [a textFieldAtIndex:0].text = initial;
    a.tag = tag;
    [a show];
}

@interface SongsController () <UIActionSheetDelegate, UIAlertViewDelegate>
@end

@implementation SongsController {
    NSMutableDictionary *_playlist;
    NSArray *_ids;
    NSString *_chosen;
    NSMutableArray *_candidates;
}
- (id)initWithPlaylist:(NSMutableDictionary *)playlist {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _playlist = playlist;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    StyleTable(self.tableView);
    if (_playlist) {
        self.title = [_playlist objectForKey:@"name"];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addSongs)];
    }
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(press:)];
    [self.tableView addGestureRecognizer:press];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:LibraryChanged object:nil];
    [self reload];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, [Player shared].currentId ? 60 : 0, 0);
}
- (void)reload {
    _ids = [[Store shared] idsOfPlaylist:_playlist];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section { return _ids.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    SongCell *cell = [SongCell cellFor:t];
    NSString *songId = [_ids objectAtIndex:path.row];
    NSDictionary *s = [[Store shared] song:songId];
    [cell setTitle:[s objectForKey:@"title"] detail:[s objectForKey:@"artist"] cover:[[Store shared] cover:songId]];
    return cell;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)path {
    [[Player shared] play:_ids at:path.row];
    [self presentViewController:[PlayerController new] animated:YES completion:nil];
}
- (NSString *)tableView:(UITableView *)t titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)path {
    return _playlist ? @"Quitar" : @"Borrar";
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    NSString *songId = [_ids objectAtIndex:path.row];
    if (_playlist) {
        [[_playlist objectForKey:@"ids"] removeObject:songId];
        [[Store shared] save];
    } else {
        [[Store shared] deleteSong:songId];
    }
}
- (void)press:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *path = [self.tableView indexPathForRowAtPoint:[g locationInView:self.tableView]];
    if (!path) return;
    _chosen = [_ids objectAtIndex:path.row];
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:[[[Store shared] song:_chosen] objectForKey:@"title"]
        delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil
        otherButtonTitles:@"Agregar a playlist", @"Cambiar nombre", @"Cambiar artista", nil];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"Cancelar"];
    sheet.tag = 1;
    [sheet showInView:self.view.window];
}
- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)i {
    if (i == sheet.cancelButtonIndex) return;
    Store *store = [Store shared];
    if (sheet.tag == 3) { // canción para esta playlist
        [[_playlist objectForKey:@"ids"] addObject:[[_candidates objectAtIndex:i] objectForKey:@"id"]];
        [store save];
    } else if (sheet.tag == 2) { // elegir playlist
        NSMutableArray *ids = [[store.playlists objectAtIndex:i] objectForKey:@"ids"];
        if (![ids containsObject:_chosen]) [ids addObject:_chosen];
        [store save];
    } else if (i == 0) {
        if (!store.playlists.count) {
            [[[UIAlertView alloc] initWithTitle:@"Primero creá una playlist" message:nil delegate:nil
                              cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
            return;
        }
        UIActionSheet *lists = [[UIActionSheet alloc] initWithTitle:@"Agregar a" delegate:self
            cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
        for (NSDictionary *p in store.playlists) [lists addButtonWithTitle:[p objectForKey:@"name"]];
        lists.cancelButtonIndex = [lists addButtonWithTitle:@"Cancelar"];
        lists.tag = 2;
        [lists showInView:self.view.window];
    } else {
        NSString *key = i == 1 ? @"title" : @"artist";
        AskName(self, i == 1 ? @"Nombre de la canción" : @"Artista", i, [[store song:_chosen] objectForKey:key]);
    }
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    NSString *text = i == a.cancelButtonIndex ? nil : [a textFieldAtIndex:0].text;
    if (!text.length) return;
    NSMutableDictionary *song = (NSMutableDictionary *)[[Store shared] song:_chosen];
    [song setObject:text forKey:a.tag == 1 ? @"title" : @"artist"];
    [[Store shared] save];
}
// "+" dentro de una playlist: elegir entre las canciones que todavía no están.
- (void)addSongs {
    NSMutableArray *ids = [_playlist objectForKey:@"ids"];
    _candidates = [NSMutableArray array];
    for (NSDictionary *s in [Store shared].songs)
        if (![ids containsObject:[s objectForKey:@"id"]]) [_candidates addObject:s];
    if (!_candidates.count) {
        [[[UIAlertView alloc] initWithTitle:@"No hay canciones para agregar" message:nil delegate:nil
                          cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
        return;
    }
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"Agregar canción" delegate:self
        cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
    for (NSDictionary *s in _candidates) [sheet addButtonWithTitle:[s objectForKey:@"title"]];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"Cancelar"];
    sheet.tag = 3;
    [sheet showInView:self.view.window];
}
@end

@interface PlaylistsController () <UIAlertViewDelegate>
@end

@implementation PlaylistsController
- (void)viewDidLoad {
    [super viewDidLoad];
    StyleTable(self.tableView);
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(create)];
    [[NSNotificationCenter defaultCenter] addObserver:self.tableView selector:@selector(reloadData) name:LibraryChanged object:nil];
}
- (void)create { AskName(self, @"Nueva playlist", 0, @""); }
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    NSString *name = i == a.cancelButtonIndex ? nil : [a textFieldAtIndex:0].text;
    if (!name.length) return;
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObjectsAndKeys:name, @"name", [NSMutableArray array], @"ids", nil];
    [[Store shared].playlists addObject:p];
    [[Store shared] save];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section { return [Store shared].playlists.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    SongCell *cell = [SongCell cellFor:t];
    NSDictionary *p = [[Store shared].playlists objectAtIndex:path.row];
    NSArray *ids = [p objectForKey:@"ids"];
    [cell setTitle:[p objectForKey:@"name"]
            detail:[NSString stringWithFormat:@"%lu canciones", (unsigned long)ids.count]
             cover:ids.count ? [[Store shared] cover:[ids objectAtIndex:0]] : nil];
    return cell;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)path {
    NSMutableDictionary *p = [[Store shared].playlists objectAtIndex:path.row];
    [self.navigationController pushViewController:[[SongsController alloc] initWithPlaylist:p] animated:YES];
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    [[Store shared].playlists removeObjectAtIndex:path.row];
    [[Store shared] save];
}
@end
