#import <AppKit/AppKit.h>
#include <stdbool.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
extern void *new_shelf(void);
extern void free_shelf(void *);
extern bool export_files(const char **,size_t,const char *,int,char *,size_t);
extern bool shake(bool,double,double,double);
extern bool add_path(void *,const char *);
extern size_t total_count(void *);
extern bool searchable(void *);
extern void search_items(void *,const char *);
extern size_t item_count(void *);
extern const char *item_path(void *,size_t);
extern void remove_item(void *,size_t);
extern void clear_items(void *);

static NSString *pathAt(void *s,NSUInteger i) {
    const char *p=item_path(s,i);
    return p ? [NSFileManager.defaultManager stringWithFileSystemRepresentation:p length:strlen(p)] : nil;
}
static NSArray<NSURL *> *files(NSPasteboard *pb) {
    NSArray *urls=[pb readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    if (urls.count) return urls;
    NSMutableArray *result=[NSMutableArray array];
    id paths=[pb propertyListForType:@"NSFilenamesPboardType"];
    if ([paths isKindOfClass:NSArray.class]) for(id path in paths)
        if ([path isKindOfClass:NSString.class] && [path isAbsolutePath])
            [result addObject:[NSURL fileURLWithPath:path]];
    return result;
}
static void label(NSString *s, NSRect r, CGFloat size, CGFloat weight, NSColor *color, BOOL center) {
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.lineBreakMode=NSLineBreakByTruncatingMiddle;
    style.alignment=center ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    [s drawInRect:r withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:size weight:weight],
      NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:style}];
}
static void box(NSRect r, CGFloat radius, NSColor *color) {
    [color setFill]; [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
static void icon(NSImage *image, NSRect r) {
    [image drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}
static NSColor *accent(void){return [NSColor colorWithSRGBRed:0.20 green:0.32 blue:0.86 alpha:1];}
static void drawActions(BOOL busy, NSColor *ink) {
    NSRect pill=NSMakeRect(139,8,83,27);
    box(pill,NSHeight(pill)/2,[accent() colorWithAlphaComponent:0.13]);
    NSString *title=busy?@"Working…":@"Actions";
    NSDictionary *attrs=@{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
                          NSForegroundColorAttributeName:ink};
    NSSize size=[title sizeWithAttributes:attrs];
    CGFloat arrow=8, gap=6, mid=NSMidY(pill);
    CGFloat left=NSMidX(pill)-(size.width+(busy?0:gap+arrow))/2;
    [title drawAtPoint:NSMakePoint(left,mid-size.height/2) withAttributes:attrs];
    if(busy)return;
    // Align the chevron to the pill center independently of font metrics.
    CGFloat x=left+size.width+gap;
    NSBezierPath *path=[NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(x,mid-1.75)];
    [path lineToPoint:NSMakePoint(x+arrow/2,mid+2.25)];
    [path lineToPoint:NSMakePoint(x+arrow,mid-1.75)];
    path.lineWidth=1.5;
    path.lineCapStyle=NSLineCapStyleRound;
    path.lineJoinStyle=NSLineJoinStyleRound;
    [ink setStroke];[path stroke];
}
static const NSInteger rows=4;
static const CGFloat trayWidth=268;
typedef struct {double y,length;} Scrollbar;
extern double shelf_height(void *);
extern Scrollbar tray_scrollbar(int,int);
extern void tray_counter(void *,int,char*,size_t);
extern int tray_press(void *,int,double,double);
extern int tray_scroll(double,bool,double*);
extern bool hide_empty(void *,bool,bool,double);
static void transferFiles(NSArray<NSURL *> *urls,NSURL *folder,BOOL moving,NSMutableSet *done,NSMutableArray *errors){
            NSFileManager *fm=[NSFileManager new];
            for(NSURL *url in urls){
                NSURL *target=[folder URLByAppendingPathComponent:url.lastPathComponent];
                NSError *error=nil;
                NSString *src=url.URLByResolvingSymlinksInPath.path;
                NSString *dst=folder.URLByResolvingSymlinksInPath.path;
                if([src isEqualToString:@"/"]||[src isEqualToString:dst]||[dst hasPrefix:[src stringByAppendingString:@"/"]]){
                    [errors addObject:@"Choose a destination outside the source folder."];continue;
                }
                if([fm fileExistsAtPath:target.path]){
                    [errors addObject:[url.lastPathComponent stringByAppendingString:@" already exists."]];continue;
                }
                BOOL success=moving?[fm moveItemAtURL:url toURL:target error:&error]:[fm copyItemAtURL:url toURL:target error:&error];
                if(success)[done addObject:url.path];else [errors addObject:error.localizedDescription?:@"Transfer failed."];
            }
}

static BOOL checkTransfers(void){
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *root=[fm.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *dir=[root URLByAppendingPathComponent:@"Target"];
    if(![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL])return NO;
    NSMutableArray *errors=[NSMutableArray array];NSMutableSet *done=[NSMutableSet set];
    NSURL *source=[root URLByAppendingPathComponent:@"Résumé.txt"];
    NSURL *target=[dir URLByAppendingPathComponent:source.lastPathComponent];
    NSData *data=[@"First" dataUsingEncoding:NSUTF8StringEncoding];
    BOOL ok=[data writeToURL:source atomically:YES];
    transferFiles(@[source],dir,NO,done,errors);
    ok &= done.count==1 && !errors.count && [fm fileExistsAtPath:source.path] && [[NSData dataWithContentsOfURL:target] isEqual:data];
    [done removeAllObjects];
    NSData *updated=[@"Second" dataUsingEncoding:NSUTF8StringEncoding];
    ok &= [updated writeToURL:source atomically:YES];
    transferFiles(@[source],dir,YES,done,errors);
    ok &= !done.count && errors.count==1 && [[NSData dataWithContentsOfURL:target] isEqual:data] && [[NSData dataWithContentsOfURL:source] isEqual:updated];
    [errors removeAllObjects];[fm removeItemAtURL:target error:NULL];
    transferFiles(@[source],dir,YES,done,errors);
    ok &= done.count==1 && !errors.count && ![fm fileExistsAtPath:source.path] && [[NSData dataWithContentsOfURL:target] isEqual:updated];
    [fm removeItemAtURL:root error:NULL];
    return ok;
}

@interface TrayPanel : NSPanel
@end
@implementation TrayPanel
-(BOOL)canBecomeKeyWindow{return YES;}
@end
@interface Tray : NSView<NSDraggingSource,NSDraggingDestination,NSSearchFieldDelegate>
@property NSSearchField *search;
@property BOOL hovering, sending, busy;
@property void *shelf;
@property NSSharingServicePicker *picker;
@property NSSet<NSString *> *outgoing;
@property NSInteger top;
@property CGFloat scroll;
@property NSPoint down;
@property NSInteger selected;
@property NSCache *icons;
-(BOOL)receive:(NSPasteboard *)pb;
-(void)refresh;
-(void)dismiss;
@end

@implementation Tray
-(CGFloat)offset{return searchable(_shelf)?36:0;}
-(void)controlTextDidChange:(NSNotification *)note{
    search_items(_shelf,_search.stringValue.UTF8String);
    _top=0;_scroll=0;_selected=-1;
    [self refresh];
}
-(void)dealloc{free_shelf(_shelf);}

-(void)dismiss{
    clear_items(_shelf);
    _top=0;
    _scroll=0;
    _selected=-1;
    [_icons removeAllObjects];
    [self refresh];
}
-(BOOL)isFlipped{return YES;}
-(BOOL)acceptsFirstMouse:(NSEvent *)e{return YES;}
-(void)refresh{
    if(!total_count(_shelf)){
        _search.stringValue=@"";
        _hovering=NO;
        [self.window orderOut:nil];
    }
    _search.hidden=!searchable(_shelf);
    _search.enabled=!_busy;
    NSWindow *window=self.window;
    if(window && NSHeight(window.frame)!=shelf_height(_shelf)){
        NSRect frame=window.frame;
        frame.origin.y=NSMaxY(frame)-shelf_height(_shelf);
        frame.size.height=shelf_height(_shelf);
        if(window.screen)frame.origin.y=MAX(frame.origin.y,NSMinY(window.screen.visibleFrame)+8);
        [window setFrame:frame display:YES];
    }
    _top=MAX(0,MIN(_top,(NSInteger)item_count(_shelf)-rows));
    self.needsDisplay=YES;
    [self removeAllToolTips];
    for(NSInteger i=_top;i<MIN((NSInteger)item_count(_shelf),_top+rows);i++)
        [self addToolTipRect:NSMakeRect(12,43+self.offset+44*(i-_top),218,42) owner:self userData:(void *)(intptr_t)i];
}
-(NSString *)view:(NSView *)v stringForToolTip:(NSToolTipTag)tag point:(NSPoint)p userData:(void *)data{
    return pathAt(_shelf,(intptr_t)data);
}
-(NSImage *)imageFor:(NSString *)p{
    NSImage *im=[_icons objectForKey:p];
    if(!im){
        im=[NSWorkspace.sharedWorkspace iconForFile:p];if(im)[_icons setObject:im forKey:p];
        QLThumbnailGenerationRequest *request=[[QLThumbnailGenerationRequest alloc]initWithFileAtURL:[NSURL fileURLWithPath:p] size:NSMakeSize(64,64) scale:2 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
        [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:request completionHandler:^(QLThumbnailRepresentation *rep,NSError *error){
            if(!rep)return;
            dispatch_async(dispatch_get_main_queue(),^{
                if([self.icons objectForKey:p]!=im)return;
                [self.icons setObject:rep.NSImage forKey:p];self.needsDisplay=YES;
            });
        }];
    }
    return im;
}
-(void)drawRect:(NSRect)dirty{
    NSColor *ink=NSColor.labelColor,*muted=NSColor.secondaryLabelColor;
    NSInteger n=item_count(_shelf);
    CGFloat h=NSHeight(self.bounds);
    if(n>1){
        for(NSInteger i=MIN(n,3)-1;i>=0;i--){
            icon([self imageFor:pathAt(_shelf,i)],NSMakeRect(11+4*i,14-3*i,21,21));
        }
    }else icon([NSImage imageWithSystemSymbolName:@"tray.and.arrow.down.fill" accessibilityDescription:nil],NSMakeRect(16,13,19,18));
    label(@"FlickTray",NSMakeRect(42,12,112,22),15,NSFontWeightSemibold,ink,NO);
    if(n)drawActions(_busy,ink);
    label(@"×",NSMakeRect(228,7,30,30),22,NSFontWeightRegular,ink,YES);
    if(!n && total_count(_shelf) && !_hovering){
        label(@"No matches",NSMakeRect(10,101,248,22),14,NSFontWeightMedium,ink,YES);
        label(@"Try another name or extension",NSMakeRect(10,125,248,22),12,NSFontWeightRegular,muted,YES);
        return;
    }
    if(!n || _hovering){
        NSRect target=NSMakeRect(11,43+self.offset,trayWidth-22,h-54-self.offset);
        box(target,13,[NSColor.controlAccentColor colorWithAlphaComponent:_hovering?0.17:0.05]);
        NSBezierPath *line=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(target,1,1) xRadius:13 yRadius:13];
        CGFloat dash[]={5,4}; if(!_hovering)[line setLineDash:dash count:2 phase:0];
        [[ink colorWithAlphaComponent:0.32] setStroke];[line stroke];
        CGFloat mid=NSMidY(target);
        icon([NSImage imageWithSystemSymbolName:@"square.stack.3d.up.fill" accessibilityDescription:nil],NSMakeRect(119,mid-28,30,29));
        label(_hovering?@"Release to add":@"Drop files here",NSMakeRect(11,mid+8,trayWidth-22,22),15,NSFontWeightSemibold,ink,YES);
        return;
    }
    for(NSInteger i=_top;i<MIN(n,_top+rows);i++){
        CGFloat y=43+self.offset+44*(i-_top);
        NSString *p=pathAt(_shelf,i);
        box(NSMakeRect(10,y,n>rows?239:248,41),9,[NSColor.labelColor colorWithAlphaComponent:0.07]);
        icon([self imageFor:p],NSMakeRect(16,y+5,31,31));
        label(p.lastPathComponent,NSMakeRect(54,y+4,n>rows?165:174,18),13,NSFontWeightMedium,ink,NO);
        label(p.stringByDeletingLastPathComponent.stringByAbbreviatingWithTildeInPath,NSMakeRect(54,y+21,n>rows?165:174,16),11,NSFontWeightRegular,muted,NO);
        label(@"×",NSMakeRect(n>rows?219:228,y+8,28,24),17,NSFontWeightRegular,muted,YES);
    }
    if(n>rows){
        // Keep the indicator visible even when the user isn't scrolling.
        Scrollbar bar=tray_scrollbar((int)n,(int)_top);
        box(NSMakeRect(257,43+self.offset,5,173),2.5,[ink colorWithAlphaComponent:0.12]);
        box(NSMakeRect(257,bar.y+self.offset,5,bar.length),2.5,[ink colorWithAlphaComponent:0.55]);
    }
    char buffer[80]={0};
    tray_counter(_shelf,(int)_top,buffer,sizeof(buffer));
    NSString *count=[NSString stringWithUTF8String:buffer];
    label(count,NSMakeRect(16,h-33,116,22),13,NSFontWeightMedium,muted,NO);
    if(n>1){
        box(NSMakeRect(137,h-41,119,30),15,accent());
        label(_search.stringValue.length?@"Drag results ↗":@"Drag all ↗",NSMakeRect(137,h-35,119,22),14,NSFontWeightSemibold,NSColor.whiteColor,YES);
    }
}
-(void)scrollWheel:(NSEvent *)e{
    _top-=tray_scroll(e.scrollingDeltaY,e.hasPreciseScrollingDeltas,&_scroll);
    [self refresh];
}
-(void)actionsAt:(NSPoint)point row:(NSInteger)row{
    if(_busy||_sending||!item_count(_shelf))return;
    NSMutableArray *urls=[NSMutableArray array];
    for(NSInteger i=0;i<item_count(_shelf);i++)
        if(row<0||i==row)[urls addObject:[NSURL fileURLWithPath:pathAt(_shelf,i)]];
    if(!urls.count)return;
    NSMenu *menu=[NSMenu new];
    NSMenuItem *heading=[menu addItemWithTitle:row<0?(_search.stringValue.length?@"Search results":@"Whole tray"):[urls.firstObject lastPathComponent] action:nil keyEquivalent:@""];
    heading.enabled=NO;
    NSInteger tag=0;
    for(NSString *name in @[@"Copy to Folder…",@"Move to Folder…",@"Create ZIP…",@"Convert to PNG…",@"Convert to JPEG…",@"Share…",@"AirDrop…",@"Quick Look",@"Show in Finder"]){
        if(tag==2||tag==5||tag==7)[menu addItem:NSMenuItem.separatorItem];
        NSMenuItem *entry=[menu addItemWithTitle:name action:@selector(performAction:) keyEquivalent:@""];
        entry.target=self;entry.tag=tag++;entry.representedObject=urls;
    }
    [menu popUpMenuPositioningItem:nil atLocation:point inView:self];
}
-(void)rightMouseDown:(NSEvent *)event{
    NSPoint p=[self convertPoint:event.locationInWindow fromView:nil];
    p.y-=self.offset;
    NSInteger row=p.y>=43&&p.y<43+44*MIN(rows,item_count(_shelf))?_top+(NSInteger)(p.y-43)/44:-1;
    p.y+=self.offset;
    [self actionsAt:p row:row];
}
-(void)report:(NSString *)message{
    NSAlert *alert=[NSAlert new];alert.messageText=@"FlickTray";alert.informativeText=message;
    [alert runModal];
}
-(void)performAction:(NSMenuItem *)entry{
    NSArray<NSURL *> *urls=entry.representedObject;
    NSInteger action=entry.tag;
    if(action==8){[NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:urls];return;}
    if(action==7){
        NSTask *preview=[NSTask new];preview.executableURL=[NSURL fileURLWithPath:@"/usr/bin/qlmanage"];
        preview.arguments=[@[@"-p"] arrayByAddingObjectsFromArray:[urls valueForKey:@"path"]];
        NSError *error=nil;if(![preview launchAndReturnError:&error])[self report:error.localizedDescription];return;
    }
    if(action==6){
        NSSharingService *air=[NSSharingService sharingServiceNamed:NSSharingServiceNameSendViaAirDrop];
        if([air canPerformWithItems:urls])[air performWithItems:urls];
        else [self report:@"AirDrop isn’t available for these items."];return;
    }
    if(action==5){
        self.picker=[[NSSharingServicePicker alloc]initWithItems:urls];
        [_picker showRelativeToRect:NSMakeRect(160,8,60,28) ofView:self preferredEdge:NSMaxYEdge];return;
    }
    NSOpenPanel *panel=NSOpenPanel.openPanel;
    panel.canChooseDirectories=YES;panel.canChooseFiles=NO;panel.canCreateDirectories=YES;
    panel.prompt=action==1?@"Move":action==0?@"Copy":@"Save";
    panel.message=action==1?@"Move originals to this folder. Existing files will be skipped.":@"Choose a destination folder.";
    [NSApp activate];_busy=YES;_search.enabled=NO;self.needsDisplay=YES;
    if([panel runModal]!=NSModalResponseOK){_busy=NO;_search.enabled=YES;self.needsDisplay=YES;return;}
    NSURL *folder=panel.URL;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSMutableSet *done=[NSMutableSet set];
        NSMutableArray *errors=[NSMutableArray array];
        if(action<2){
            transferFiles(urls,folder,action==1,done,errors);
        }else{
            NSMutableData *data=[NSMutableData dataWithLength:urls.count*sizeof(char *)];
            const char **paths=data.mutableBytes;
            for(NSUInteger i=0;i<urls.count;i++)paths[i]=urls[i].fileSystemRepresentation;
            char message[1024]={0};
            if(!export_files(paths,urls.count,folder.fileSystemRepresentation,(int)action-2,message,sizeof(message)))
                [errors addObject:[NSString stringWithUTF8String:message]?:@"Export failed."];
        }
        dispatch_async(dispatch_get_main_queue(),^{
            self.busy=NO;
            for(NSInteger i=(NSInteger)item_count(self.shelf)-1;i>=0;i--)
                if([done containsObject:pathAt(self.shelf,i)])remove_item(self.shelf,i);
            [self refresh];
            if(errors.count)[self report:[errors componentsJoinedByString:@"\n"]];
            else [NSWorkspace.sharedWorkspace openURL:folder];
        });
    });
}
-(void)mouseDown:(NSEvent *)e{
    if(_busy)return;
    _down=[self convertPoint:e.locationInWindow fromView:nil];
    _selected=-1;
    if(_down.y<43&&_down.x>=137&&_down.x<225&&item_count(_shelf)){
        [self actionsAt:_down row:-1];return;
    }
    if(_down.y>=43&&_down.y<43+self.offset)return;
    int action=tray_press(_shelf,(int)_top,_down.x,_down.y>=43?_down.y-self.offset:_down.y);
    switch(action){
        case -3: [self dismiss];break;
        case -4: [self.window performWindowDragWithEvent:e];break;
        case -5: [self refresh];break;
        default: _selected=action;
    }
}
-(void)draggingSession:(NSDraggingSession *)session willBeginAtPoint:(NSPoint)point{
    _sending=YES;
}
-(void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)op{
    _sending=NO;
    if(op!=NSDragOperationNone){
        for(NSInteger i=(NSInteger)item_count(_shelf)-1;i>=0;i--){
            if([_outgoing containsObject:pathAt(_shelf,i)])remove_item(_shelf,i);
        }
        [self refresh];
    }
    _outgoing=nil;
}
-(void)mouseDragged:(NSEvent *)e{
    NSPoint p=[self convertPoint:e.locationInWindow fromView:nil];
    if(_selected==-1 || hypot(p.x-_down.x,p.y-_down.y)<3)return;
    NSMutableArray *items=[NSMutableArray array];
    NSMutableSet *paths=[NSMutableSet set];
    NSInteger selection=_selected; _selected=-1;
    for(NSInteger i=0;i<item_count(_shelf);i++){
        if(selection!=-2 && selection!=i)continue;
        NSString *path=pathAt(_shelf,i);
        if(![NSFileManager.defaultManager fileExistsAtPath:path])continue;
        NSDraggingItem *d=[[NSDraggingItem alloc]initWithPasteboardWriter:[NSURL fileURLWithPath:path]];
        [d setDraggingFrame:NSMakeRect(p.x-16,p.y-16,32,32) contents:[self imageFor:path]];
        [items addObject:d];
        [paths addObject:path];
    }
    if(items.count){
        _outgoing=paths;
        [self beginDraggingSessionWithItems:items event:e source:self];
    }
    else NSBeep();
}
-(NSDragOperation)draggingSession:(NSDraggingSession *)s sourceOperationMaskForDraggingContext:(NSDraggingContext)c{return NSDragOperationCopy;}
-(NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender{
    if(_busy || sender.draggingSource==self || !(sender.draggingSourceOperationMask & NSDragOperationCopy))return NSDragOperationNone;
    _hovering=YES;self.needsDisplay=YES;return NSDragOperationCopy;
}
-(void)draggingExited:(id<NSDraggingInfo>)sender{_hovering=NO;self.needsDisplay=YES;}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)sender{
    _hovering=NO;self.needsDisplay=YES;return [self receive:sender.draggingPasteboard];
}
-(BOOL)receive:(NSPasteboard *)pb{
    NSArray *urls=files(pb);
    if(urls.count){_search.stringValue=@"";search_items(_shelf,"");}
    for(NSURL *url in urls)add_path(_shelf,url.fileSystemRepresentation);
    _top=(NSInteger)item_count(_shelf)-rows;[self refresh];return urls.count>0;
}
@end

@interface Controller : NSObject<NSApplicationDelegate>
@property NSStatusItem *status;
@property NSMutableArray<Tray *> *trays;
@property NSMutableArray<NSPanel *> *panels;
@property NSPanel *panel;
@property Tray *tray;
@property NSInteger generation;
@property BOOL isFile;
@property BOOL paused;

@property NSTimer *timer;
@end
@implementation Controller
-(void)spawn{
    for(Tray *view in _trays)if(!total_count(view.shelf)&&!view.busy){
        _tray=view;_panel=(NSPanel *)view.window;return;
    }
    _tray=[Tray new];_tray.shelf=new_shelf();

    _panel=[[TrayPanel alloc]initWithContentRect:NSMakeRect(0,0,trayWidth,shelf_height(_tray.shelf)) styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    _panel.becomesKeyOnlyIfNeeded=YES;
    _panel.opaque=NO;_panel.backgroundColor=NSColor.clearColor;_panel.hasShadow=YES;
    _panel.level=NSFloatingWindowLevel;_panel.hidesOnDeactivate=NO;
    _panel.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
    _tray.icons=[NSCache new];_tray.icons.countLimit=100;
    NSGlassEffectView *glass=[[NSGlassEffectView alloc] initWithFrame:_panel.contentView.bounds];
    glass.style=NSGlassEffectViewStyleRegular;
    glass.cornerRadius=22;
    _tray.frame=glass.bounds;
    _tray.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    _tray.search=[[NSSearchField alloc]initWithFrame:NSMakeRect(11,43,246,28)];
    _tray.search.placeholderString=@"Search files and folders";
    _tray.search.sendsSearchStringImmediately=YES;
    _tray.search.delegate=_tray;
    _tray.search.hidden=YES;
    [_tray addSubview:_tray.search];
    glass.contentView=_tray;
    _panel.contentView=glass;
    [_tray registerForDraggedTypes:@[NSPasteboardTypeFileURL,@"NSFilenamesPboardType"]];
    [_trays addObject:_tray];[_panels addObject:_panel];
}
-(void)applicationDidFinishLaunching:(NSNotification *)note{
    _trays=[NSMutableArray array];_panels=[NSMutableArray array];[self spawn];
    _status=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    _status.button.image=[NSImage imageWithSystemSymbolName:@"tray.and.arrow.down" accessibilityDescription:@"FlickTray"];
    _status.button.toolTip=@"FlickTray";
    NSMenu *menu=[NSMenu new];
    for(NSArray *pair in @[@[@"Show Tray",@"show:"],@[@"Pause Shake Detection",@"pause:"],@[@"Quit FlickTray",@"quit:"]]){
        NSMenuItem *item=[menu addItemWithTitle:pair[0] action:NSSelectorFromString(pair[1]) keyEquivalent:@""];
        item.target=self;
    }
    _status.menu=menu;
    NSApp.servicesProvider=self;
    _generation=[NSPasteboard pasteboardWithName:NSPasteboardNameDrag].changeCount;
    _timer=[NSTimer timerWithTimeInterval:1./60 target:self selector:@selector(poll:) userInfo:nil repeats:YES];
    _timer.tolerance=0.004;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    if([NSProcessInfo.processInfo.arguments containsObject:@"--check"]){
        NSPasteboard *pb=[NSPasteboard pasteboardWithUniqueName];
        [pb writeObjects:@[NSBundle.mainBundle.bundleURL,[NSURL fileURLWithPath:@"/Applications"]]];
        NSString *error=nil;
        [self addToTray:pb userData:nil error:&error];
        [_tray receive:pb];
        [_panel display];
        BOOL ok=!error && item_count(_tray.shelf)==2 && _panel.visible && NSEqualSizes(_tray.frame.size,NSMakeSize(268,180)) && ((NSGlassEffectView *)_panel.contentView).contentView==_tray;
        Tray *original=_tray;
        [self spawn];[_tray receive:pb];[self presentTray];
        ok &= _tray!=original && original.window.visible && item_count(_tray.shelf)==2;
        [_tray dismiss];
        ok &= item_count(original.shelf)==2 && !_panel.visible;
        _tray=original;_panel=(NSPanel *)original.window;
        [pb releaseGlobally];
        _tray.outgoing=[NSSet setWithObject:pathAt(_tray.shelf,0)];
        [_tray draggingSession:nil endedAtPoint:NSZeroPoint operation:NSDragOperationNone];
        ok &= item_count(_tray.shelf)==2 && _panel.visible;
        for(int remaining=1;remaining>=0;remaining--){
            _tray.outgoing=[NSSet setWithObject:pathAt(_tray.shelf,0)];
            [_tray draggingSession:nil endedAtPoint:NSZeroPoint operation:NSDragOperationCopy];
            ok &= NSHeight(_tray.frame)==shelf_height(_tray.shelf);
            ok &= item_count(_tray.shelf)==remaining && _panel.visible==(remaining>0);
        }
        [self show:nil];
        ok &= !_panel.visible;
        [self presentTray];
        [self updateVisibility:YES time:1];
        ok &= _panel.visible;
        [self updateVisibility:NO time:2];
        [self updateVisibility:NO time:2.5];
        ok &= !_panel.visible;
        [self presentTray];
        add_path(_tray.shelf,"/Applications");
        [_tray refresh];
        [_tray dismiss];
        ok &= !item_count(_tray.shelf) && !_panel.visible && _tray.top==0 && _tray.scroll==0;
        for(int i=0;i<8;i++)add_path(_tray.shelf,[[NSString stringWithFormat:@"/tmp/Note-%d.pdf",i] UTF8String]);
        [self presentTray];
        ok &= !_tray.search.hidden && NSHeight(_panel.frame)==304;
        [_panel makeKeyWindow];[_panel makeFirstResponder:_tray.search];
        ok &= _tray.search.currentEditor!=nil;
        _tray.search.stringValue=@"NOTE-4";[_tray controlTextDidChange:nil];
        ok &= item_count(_tray.shelf)==1 && [pathAt(_tray.shelf,0) hasSuffix:@"Note-4.pdf"];
        _tray.search.stringValue=@"absent";[_tray controlTextDidChange:nil];
        [self updateVisibility:NO time:12];[self updateVisibility:NO time:13];
        ok &= _panel.visible && item_count(_tray.shelf)==0 && total_count(_tray.shelf)==8;
        _tray.search.stringValue=@"";[_tray controlTextDidChange:nil];
        ok &= item_count(_tray.shelf)==8;
        [_tray dismiss];
        ok &= checkTransfers();
        NSLog(@"Tray integration %@",ok?@"PASS":@"FAIL");exit(ok?0:1);
    }

}
-(void)poll:(NSTimer *)timer{
    BOOL active=NO;
    BOOL sending=NO;for(Tray *view in _trays)sending|=view.sending;
    if(!_paused && !sending && (NSEvent.pressedMouseButtons & 1)){
        NSPasteboard *pb=[NSPasteboard pasteboardWithName:NSPasteboardNameDrag];
        if(pb.changeCount!=_generation){
            _generation=pb.changeCount;
            _isFile=[pb availableTypeFromArray:@[NSPasteboardTypeFileURL,@"NSFilenamesPboardType"]]!=nil;
        }
        active=_isFile;
    } else {
        _isFile=NO;
    }
    NSPoint p=active?NSEvent.mouseLocation:NSZeroPoint;
    double now=NSProcessInfo.processInfo.systemUptime;
    if(shake(active,now,p.x,p.y)){[self spawn];[self presentTray];}
    [self updateVisibility:active time:now];
}
// Allow AppKit to finish delivering a drop after mouse-up.
-(void)updateVisibility:(BOOL)active time:(double)now{
    if(hide_empty(_tray.shelf,active,_panel.visible,now))[_tray refresh];
}
-(BOOL)validateMenuItem:(NSMenuItem *)item{
    if(item.action!=@selector(show:))return YES;
    for(Tray *view in _trays)if(total_count(view.shelf))return YES;
    return NO;
}
-(void)show:(id)sender{
    for(Tray *view in _trays)if(total_count(view.shelf))[view.window orderFrontRegardless];
    if(total_count(_tray.shelf))[self presentTray];
}
-(void)presentTray{
    NSPoint p=NSEvent.mouseLocation;
    NSScreen *screen=NSScreen.mainScreen;
    for(NSScreen *s in NSScreen.screens)if(NSPointInRect(p,s.frame)){screen=s;break;}
    NSRect f=NSInsetRect(screen.visibleFrame,8,8);
    [_panel setFrameOrigin:NSMakePoint(MAX(NSMinX(f),MIN(NSMaxX(f)-trayWidth,p.x-trayWidth/2)),
                                     MAX(NSMinY(f),MIN(NSMaxY(f)-shelf_height(_tray.shelf),p.y-shelf_height(_tray.shelf)/2+16)))];
    if(total_count(_tray.shelf))[_tray refresh];
    [_panel orderFrontRegardless];
}
-(void)pause:(NSMenuItem *)item{_paused=!_paused;item.state=_paused?NSControlStateValueOn:NSControlStateValueOff;}
-(void)quit:(id)sender{[NSApp terminate:nil];}
-(BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible{[self show:nil];return YES;}
-(void)addToTray:(NSPasteboard *)pb userData:(NSString *)data error:(NSString **)error{
    if(_tray.busy)[self spawn];
    if([_tray receive:pb])[self show:nil];
    else if(error)*error=@"Select files or folders in Finder.";
}
@end
int run_app(void){
    @autoreleasepool{
        NSApplication *app=NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) Controller *delegate=[Controller new];app.delegate=delegate;
        [app run];
        app.delegate=nil;
        (void)delegate;
    }
    return 0;
}
