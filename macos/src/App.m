#import <AppKit/AppKit.h>
#include <stdbool.h>
extern bool shake(bool,double,double,double);
extern bool add_path(const char *);
extern size_t item_count(void);
extern const char *item_path(size_t);
extern void remove_item(size_t);
extern void clear_items(void);

static NSString *pathAt(NSUInteger i) {
    const char *p=item_path(i);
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
static const NSInteger rows=4;
static const CGFloat trayWidth=268;
static CGFloat trayHeight(void){
    return item_count()?92+44*MIN(item_count(),rows):148;
}
@interface Tray : NSView<NSDraggingSource,NSDraggingDestination>
@property BOOL hovering, sending;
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
-(void)dismiss{
    clear_items();
    _top=0;
    _scroll=0;
    _selected=-1;
    [_icons removeAllObjects];
    [self refresh];
}
-(BOOL)isFlipped{return YES;}
-(BOOL)acceptsFirstMouse:(NSEvent *)e{return YES;}
-(void)refresh{
    if(!item_count()){
        _hovering=NO;
        [self.window orderOut:nil];
    }
    NSWindow *window=self.window;
    if(window && NSHeight(window.frame)!=trayHeight()){
        NSRect frame=window.frame;
        frame.origin.y=NSMaxY(frame)-trayHeight();
        frame.size.height=trayHeight();
        if(window.screen)frame.origin.y=MAX(frame.origin.y,NSMinY(window.screen.visibleFrame)+8);
        [window setFrame:frame display:YES];
    }
    _top=MAX(0,MIN(_top,(NSInteger)item_count()-rows));
    self.needsDisplay=YES;
    [self removeAllToolTips];
    for(NSInteger i=_top;i<MIN((NSInteger)item_count(),_top+rows);i++)
        [self addToolTipRect:NSMakeRect(12,43+44*(i-_top),218,42) owner:self userData:(void *)(intptr_t)i];
}
-(NSString *)view:(NSView *)v stringForToolTip:(NSToolTipTag)tag point:(NSPoint)p userData:(void *)data{
    return pathAt((intptr_t)data);
}
-(NSImage *)imageFor:(NSString *)p{
    NSImage *im=[_icons objectForKey:p];
    if(!im){im=[NSWorkspace.sharedWorkspace iconForFile:p];if(im)[_icons setObject:im forKey:p];}
    return im;
}
-(void)drawRect:(NSRect)dirty{
    NSColor *ink=NSColor.labelColor,*muted=NSColor.secondaryLabelColor;
    NSInteger n=item_count();
    CGFloat h=NSHeight(self.bounds);
    icon([NSImage imageWithSystemSymbolName:@"tray.and.arrow.down.fill" accessibilityDescription:nil],NSMakeRect(16,13,19,18));
    label(@"FlickTray",NSMakeRect(42,12,112,22),15,NSFontWeightSemibold,ink,NO);
    label(@"×",NSMakeRect(228,7,30,30),22,NSFontWeightRegular,ink,YES);
    if(!n || _hovering){
        NSRect target=NSMakeRect(11,43,trayWidth-22,h-54);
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
        CGFloat y=43+44*(i-_top);
        NSString *p=pathAt(i);
        box(NSMakeRect(10,y,n>rows?239:248,41),9,[NSColor.labelColor colorWithAlphaComponent:0.07]);
        icon([self imageFor:p],NSMakeRect(16,y+5,31,31));
        label(p.lastPathComponent,NSMakeRect(54,y+4,n>rows?165:174,18),13,NSFontWeightMedium,ink,NO);
        label(p.stringByDeletingLastPathComponent.stringByAbbreviatingWithTildeInPath,NSMakeRect(54,y+21,n>rows?165:174,16),11,NSFontWeightRegular,muted,NO);
        label(@"×",NSMakeRect(n>rows?219:228,y+8,28,24),17,NSFontWeightRegular,muted,YES);
    }
    if(n>rows){
        // Keep the indicator visible even when the user isn't scrolling.
        CGFloat trackHeight=44*rows-3;
        CGFloat thumbHeight=MAX(24,trackHeight*(CGFloat)rows/n);
        CGFloat progress=(CGFloat)_top/(n-rows);
        box(NSMakeRect(257,43,5,trackHeight),2.5,[ink colorWithAlphaComponent:0.12]);
        box(NSMakeRect(257,43+progress*(trackHeight-thumbHeight),5,thumbHeight),2.5,[ink colorWithAlphaComponent:0.55]);
    }
    NSString *count=n>rows?[NSString stringWithFormat:@"%ld–%ld of %ld",_top+1,_top+rows,n]:
        [NSString stringWithFormat:@"%ld %@",n,n==1?@"item":@"items"];
    label(count,NSMakeRect(16,h-33,116,22),13,NSFontWeightMedium,muted,NO);
    if(n>1){
        box(NSMakeRect(137,h-41,119,30),15,accent());
        label(@"Drag all ↗",NSMakeRect(137,h-35,119,22),14,NSFontWeightSemibold,NSColor.whiteColor,YES);
    }
}
-(void)scrollWheel:(NSEvent *)e{
    _scroll+=e.hasPreciseScrollingDeltas?e.scrollingDeltaY:44*e.scrollingDeltaY;
    NSInteger steps=_scroll/44;
    _scroll-=steps*44; _top-=steps;[self refresh];
}
-(void)mouseDown:(NSEvent *)e{
    _down=[self convertPoint:e.locationInWindow fromView:nil];_selected=-1;
    if(_down.y<43){
        if(_down.x>=228)[self dismiss];
        else [self.window performWindowDragWithEvent:e];
    }else if(_down.y>=NSHeight(self.bounds)-41 && _down.x>=137 && item_count()>1)_selected=-2;
    else if(_down.y>=43 && _down.y<43+44*rows){
        NSInteger i=_top+(NSInteger)(_down.y-43)/44;
        if(i>=item_count())return;
        if(item_count()>rows && _down.x>=249)return;
        if(_down.x>=(item_count()>rows?219:228)){remove_item(i);[self refresh];}
        else _selected=i;
    }
}
-(void)draggingSession:(NSDraggingSession *)session willBeginAtPoint:(NSPoint)point{
    _sending=YES;
}
-(void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)op{
    _sending=NO;
    if(op!=NSDragOperationNone){
        for(NSInteger i=(NSInteger)item_count()-1;i>=0;i--){
            if([_outgoing containsObject:pathAt(i)])remove_item(i);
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
    for(NSInteger i=0;i<item_count();i++){
        if(selection!=-2 && selection!=i)continue;
        NSString *path=pathAt(i);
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
    if(sender.draggingSource==self || !(sender.draggingSourceOperationMask & NSDragOperationCopy))return NSDragOperationNone;
    _hovering=YES;self.needsDisplay=YES;return NSDragOperationCopy;
}
-(void)draggingExited:(id<NSDraggingInfo>)sender{_hovering=NO;self.needsDisplay=YES;}
-(BOOL)performDragOperation:(id<NSDraggingInfo>)sender{
    _hovering=NO;self.needsDisplay=YES;return [self receive:sender.draggingPasteboard];
}
-(BOOL)receive:(NSPasteboard *)pb{
    NSArray *urls=files(pb);
    for(NSURL *url in urls)add_path(url.fileSystemRepresentation);
    _top=(NSInteger)item_count()-rows;[self refresh];return urls.count>0;
}
@end

@interface Controller : NSObject<NSApplicationDelegate>
@property NSStatusItem *status;
@property NSPanel *panel;
@property Tray *tray;
@property NSInteger generation;
@property BOOL isFile;
@property BOOL paused;
@property double releasedAt;
@property NSTimer *timer;
@end
@implementation Controller
-(void)applicationDidFinishLaunching:(NSNotification *)note{
    _panel=[[NSPanel alloc]initWithContentRect:NSMakeRect(0,0,trayWidth,trayHeight()) styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    _panel.opaque=NO;_panel.backgroundColor=NSColor.clearColor;_panel.hasShadow=YES;
    _panel.level=NSFloatingWindowLevel;_panel.hidesOnDeactivate=NO;
    _panel.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
    _tray=[Tray new];_tray.icons=[NSCache new];_tray.icons.countLimit=100;
    NSGlassEffectView *glass=[[NSGlassEffectView alloc] initWithFrame:_panel.contentView.bounds];
    glass.style=NSGlassEffectViewStyleRegular;
    glass.cornerRadius=22;
    _tray.frame=glass.bounds;
    _tray.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    glass.contentView=_tray;
    _panel.contentView=glass;
    [_tray registerForDraggedTypes:@[NSPasteboardTypeFileURL,@"NSFilenamesPboardType"]];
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
        BOOL ok=!error && item_count()==2 && _panel.visible && NSEqualSizes(_tray.frame.size,NSMakeSize(268,180)) && glass.contentView==_tray;
        [pb releaseGlobally];
        _tray.outgoing=[NSSet setWithObject:pathAt(0)];
        [_tray draggingSession:nil endedAtPoint:NSZeroPoint operation:NSDragOperationNone];
        ok &= item_count()==2 && _panel.visible;
        for(int remaining=1;remaining>=0;remaining--){
            _tray.outgoing=[NSSet setWithObject:pathAt(0)];
            [_tray draggingSession:nil endedAtPoint:NSZeroPoint operation:NSDragOperationCopy];
            ok &= NSHeight(_tray.frame)==trayHeight();
            ok &= item_count()==remaining && _panel.visible==(remaining>0);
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
        add_path("/Applications");
        [_tray refresh];
        [_tray dismiss];
        ok &= !item_count() && !_panel.visible && _tray.top==0 && _tray.scroll==0;
        NSLog(@"Tray integration %@",ok?@"PASS":@"FAIL");exit(ok?0:1);
    }

}
-(void)poll:(NSTimer *)timer{
    BOOL active=NO;
    if(!_paused && !_tray.sending && (NSEvent.pressedMouseButtons & 1)){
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
    if(shake(active,now,p.x,p.y))[self presentTray];
    [self updateVisibility:active time:now];
}
// Allow AppKit to finish delivering a drop after mouse-up.
-(void)updateVisibility:(BOOL)active time:(double)now{
    if(active || !_panel.visible || item_count()){
        _releasedAt=0;
    }else if(!_releasedAt){
        _releasedAt=now;
    }else if(now-_releasedAt>=0.35){
        [_tray refresh];
        _releasedAt=0;
    }
}
-(BOOL)validateMenuItem:(NSMenuItem *)item{
    return item.action!=@selector(show:) || item_count()>0;
}
-(void)show:(id)sender{
    if(item_count())[self presentTray];
}
-(void)presentTray{
    NSPoint p=NSEvent.mouseLocation;
    NSScreen *screen=NSScreen.mainScreen;
    for(NSScreen *s in NSScreen.screens)if(NSPointInRect(p,s.frame)){screen=s;break;}
    NSRect f=NSInsetRect(screen.visibleFrame,8,8);
    [_panel setFrameOrigin:NSMakePoint(MAX(NSMinX(f),MIN(NSMaxX(f)-trayWidth,p.x-trayWidth/2)),
                                     MAX(NSMinY(f),MIN(NSMaxY(f)-trayHeight(),p.y-trayHeight()/2+16)))];
    if(item_count())[_tray refresh];
    [_panel orderFrontRegardless];
}
-(void)pause:(NSMenuItem *)item{_paused=!_paused;item.state=_paused?NSControlStateValueOn:NSControlStateValueOff;}
-(void)quit:(id)sender{[NSApp terminate:nil];}
-(BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible{[self show:nil];return YES;}
-(void)addToTray:(NSPasteboard *)pb userData:(NSString *)data error:(NSString **)error{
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
