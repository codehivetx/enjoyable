//
//  EnjoyableApplicationDelegate.m
//  Enjoy
//
//  Created by Sam McCall on 4/05/09.
//

#import "EnjoyableApplicationDelegate.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/hidsystem/IOHIDLib.h>

#import "NJMapping.h"
#import "NJInput.h"
#import "NJEvents.h"

@implementation EnjoyableApplicationDelegate {
    NSStatusItem *statusItem;
    NSMutableArray *_errors;
}

- (void)didSwitchApplication:(NSNotification *)note {
    NSRunningApplication *activeApp = note.userInfo[NSWorkspaceApplicationKey];
    if (activeApp)
        [self.ic activateMappingForProcess:activeApp];
}

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    [NSNotificationCenter.defaultCenter
        addObserver:self
        selector:@selector(mappingDidChange:)
        name:NJEventMappingChanged
        object:nil];
    [NSNotificationCenter.defaultCenter
        addObserver:self
        selector:@selector(eventSimulationStarted:)
        name:NJEventSimulationStarted
        object:nil];
    [NSNotificationCenter.defaultCenter
        addObserver:self
        selector:@selector(eventSimulationStopped:)
        name:NJEventSimulationStopped
        object:nil];

    [self.ic load];
    [self.mvc.mappingList reloadData];
    [self.mvc changedActiveMappingToIndex:
     [self.ic indexOfMapping:
      self.ic.currentMapping]];

    statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:36];
    statusItem.button.image = [NSImage imageNamed:@"Status Menu Icon Disabled"];
    statusItem.menu = self.statusItemMenu;
    statusItem.target = self;

    [self installPermissionWarningButton];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self installPermissionWarningButton];
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"hidden in status item"]
        && NSRunningApplication.currentApplication.wasLaunchedAsLoginItemOrResume)
        [self transformIntoElement:nil];
    else
        [self.window makeKeyAndOrderFront:nil];

    [self updatePermissionWarning];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)theApplication
                    hasVisibleWindows:(BOOL)flag {
    [self restoreToForeground:theApplication];
    return NO;
}

- (void)restoreToForeground:(id)sender {
    ProcessSerialNumber psn = { 0, kCurrentProcess };
    TransformProcessType(&psn, kProcessTransformToForegroundApplication);
    [NSApplication.sharedApplication activateIgnoringOtherApps:YES];
    [self.window makeKeyAndOrderFront:sender];
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(transformIntoElement:)
                                               object:self];
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"hidden in status item"];
}

- (void)applicationWillBecomeActive:(NSNotification *)notification {
    if (self.window.isVisible)
        [self restoreToForeground:notification];
    [self installPermissionWarningButton];
    [self updatePermissionWarning];
}

- (void)transformIntoElement:(id)sender {
    ProcessSerialNumber psn = { 0, kCurrentProcess };
    TransformProcessType(&psn, kProcessTransformToUIElementApplication);
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"hidden in status item"];
}

- (void)flashStatusItem {
    if ([statusItem.button.image.name isEqualToString:@"Status Menu Icon"]) {
        statusItem.button.image = [NSImage imageNamed:@"Status Menu Icon Disabled"];
    } else {
        statusItem.button.image = [NSImage imageNamed:@"Status Menu Icon"];
    }
    
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)theApplication {
    [theApplication hide:theApplication];
    // If we turn into a UIElement right away, the application cancels
    // the deactivation events. The dock icon disappears, but an
    // unresponsive menu bar remains until the user clicks somewhere.
    // So delay just long enough to be past the end handling that.
    [self performSelector:@selector(transformIntoElement:) withObject:self afterDelay:0.001];
    return NO;
}

- (void)eventSimulationStarted:(NSNotification *)note {
    self.simulatingEventsButton.state = NSControlStateValueOn;
    statusItem.button.image = [NSImage imageNamed:@"Status Menu Icon"];
    [NSProcessInfo.processInfo
        disableAutomaticTermination:@"Event simulation running."];
    [NSWorkspace.sharedWorkspace.notificationCenter
        addObserver:self
        selector:@selector(didSwitchApplication:)
        name:NSWorkspaceDidActivateApplicationNotification
        object:nil];
}

- (void)eventSimulationStopped:(NSNotification *)note {
    self.simulatingEventsButton.state = NSControlStateValueOff;
    statusItem.button.image = [NSImage imageNamed:@"Status Menu Icon Disabled"];
    [NSProcessInfo.processInfo
        enableAutomaticTermination:@"Event simulation running."];
    [NSWorkspace.sharedWorkspace.notificationCenter
        removeObserver:self
        name:NSWorkspaceDidActivateApplicationNotification
        object:nil];
}

- (void)mappingDidChange:(NSNotification *)note {
    NSUInteger idx = [note.userInfo[NJMappingIndexKey] intValue];
    [self.mvc changedActiveMappingToIndex:idx];

    if (!self.window.isVisible)
        for (int i = 0; i < 4; ++i)
            [self performSelector:@selector(flashStatusItem)
                       withObject:self
                       afterDelay:0.2 * i];
    [self loadOutputForInput:self.dvc.selectedHandler];
}

- (NSMenu *)applicationDockMenu:(NSApplication *)sender {
    return self.dockMenu;
}

- (void)showNextError {
    if (!self.window.attachedSheet && _errors.count) {
        NSError *error = _errors.lastObject;
        [_errors removeLastObject];
        [NSApplication.sharedApplication activateIgnoringOtherApps:YES];
        [self.window makeKeyAndOrderFront:nil];
        [self.window presentError:error
                   modalForWindow:self.window
                         delegate:self
               didPresentSelector:@selector(didPresentErrorWithRecovery:contextInfo:)
                      contextInfo:nil];
    }
}

- (void)didPresentErrorWithRecovery:(BOOL)didRecover
                        contextInfo:(void *)contextInfo {
    [self showNextError];
}

- (void)presentErrorSheet:(NSError *)error {
    if (!_errors)
        _errors = [[NSMutableArray alloc] initWithCapacity:1];
    [_errors insertObject:error atIndex:0];
    [self showNextError];
}

- (BOOL)application:(NSApplication *)sender openFile:(NSString *)filename {
    [self restoreToForeground:sender];
    NSError *error;
    NSURL *URL = [NSURL fileURLWithPath:filename];
    NJMapping *mapping = [NJMapping mappingWithContentsOfURL:URL
                                                       error:&error];
    if ([[self.ic mappingForKey:mapping.name] hasConflictWith:mapping]) {
        [self promptForMapping:mapping atIndex:self.ic.mappings.count];
    } else if ([self.ic  mappingForKey:mapping.name]) {
        [[self.ic mappingForKey:mapping.name] mergeEntriesFrom:mapping];
    } else if (mapping) {
        [self.mvc beginUpdates];
        [self.ic addMapping:mapping];
        [self.mvc addedMappingAtIndex:self.ic.mappings.count - 1 startEditing:NO];
        [self.mvc endUpdates];
        [self.ic activateMapping:mapping];
    } else {
        [self presentErrorSheet:error];
    }
    return !!mapping;
}

- (void)mappingWasChosen:(NJMapping *)mapping {
    [self.ic activateMapping:mapping];
}

- (void)mappingListShouldOpen {
    [self restoreToForeground:self];
    [self.mvc mappingTriggerClicked:self];
}

- (void)importMappingClicked:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[
        [UTType typeWithFilenameExtension:@"enjoyable"],
        [UTType typeWithFilenameExtension:@"json"],
        [UTType typeWithFilenameExtension:@"txt"],
    ];
    [panel beginSheetModalForWindow:self.window
                  completionHandler:^(NSInteger result) {
                      if (result != NSModalResponseOK)
                          return;
                      [panel close];
                      NSError *error;
                      NJMapping *mapping = [NJMapping mappingWithContentsOfURL:panel.URL
                                                                         error:&error];
                      if ([[self.ic mappingForKey:mapping.name] hasConflictWith:mapping]) {
                          [self promptForMapping:mapping atIndex:self.ic.mappings.count];
                      } else if ([self.ic mappingForKey:mapping.name]) {
                          [[self.ic mappingForKey:mapping.name] mergeEntriesFrom:mapping];
                      } else if (mapping) {
                          [self.ic addMapping:mapping];
                      } else {
                          [self presentErrorSheet:error];
                      }
                  }];
    
}

- (void)exportMappingClicked:(id)sender {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[ [UTType typeWithFilenameExtension:@"enjoyable"] ];
    NJMapping *mapping = self.ic.currentMapping;
    panel.nameFieldStringValue = [mapping.name stringByFixingPathComponent];
    [panel beginSheetModalForWindow:self.window
                  completionHandler:^(NSInteger result) {
                      if (result != NSModalResponseOK)
                          return;
                      [panel close];
                      NSError *error;
                      if (![mapping writeToURL:panel.URL error:&error]) {
                          [self presentErrorSheet:error];
                      }
                  }];
}

- (void)mappingConflictDidResolve:(NSAlert *)alert
                       returnCode:(NSInteger)returnCode
                      contextInfo:(void *)contextInfo {
    NSDictionary *userInfo = CFBridgingRelease(contextInfo);
    NJMapping *oldMapping = userInfo[@"old mapping"];
    NJMapping *newMapping = userInfo[@"new mapping"];
    NSInteger idx = [userInfo[@"index"] intValue];
    [alert.window orderOut:nil];
    
    if (returnCode == NSAlertFirstButtonReturn) {  // Merge
        [self.ic mergeMapping:newMapping intoMapping:oldMapping];
        [self.ic activateMapping:oldMapping];
        return;
    }
    
    if (returnCode == NSAlertThirdButtonReturn) { // New Mapping
        [self.mvc beginUpdates];
        [self.ic addMapping:newMapping];
        [self.mvc addedMappingAtIndex:idx startEditing:YES];
        [self.mvc endUpdates];
        [self.ic activateMapping:newMapping];
        return;
    }
    
    // ASSUME: Cancel, other.
}

- (void)promptForMapping:(NJMapping *)mapping atIndex:(NSInteger)idx {
    NJMapping *mergeInto = [self.ic mappingForKey:mapping.name];
    NSAlert *conflictAlert = [[NSAlert alloc] init];
    conflictAlert.messageText = NSLocalizedString(@"import conflict prompt", @"Title of import conflict alert");
    conflictAlert.informativeText =
    [NSString stringWithFormat:NSLocalizedString(@"import conflict in %@", @"Explanation of import conflict"),
     mapping.name];
    [conflictAlert addButtonWithTitle:NSLocalizedString(@"import and merge", @"button to merge imported mappings")];
    [conflictAlert addButtonWithTitle:NSLocalizedString(@"cancel import", @"button to cancel import")];
    [conflictAlert addButtonWithTitle:NSLocalizedString(@"import new mapping", @"button to import as new mapping")];
    [conflictAlert beginSheetModalForWindow:self.window
                           completionHandler:^(NSInteger result) {
                               NSDictionary *userInfo = @{ @"index": @(idx),
                                                           @"old mapping": mergeInto,
                                                           @"new mapping": mapping };
                               [self mappingConflictDidResolve:conflictAlert
                                                    returnCode:result
                                                   contextInfo:(void *)CFBridgingRetain(userInfo)];
                           }];
}

- (NSInteger)numberOfMappings:(NJMappingsViewController *)mvc {
    return self.ic.mappings.count;
}

- (NJMapping *)mappingsViewController:(NJMappingsViewController *)mvc
                      mappingForIndex:(NSUInteger)idx {
    return self.ic.mappings[idx];
}

- (void)mappingsViewController:(NJMappingsViewController *)mvc
          renameMappingAtIndex:(NSInteger)index
                        toName:(NSString *)name {
    [self.ic renameMapping:self.ic.mappings[index] to:name];
}

- (BOOL)mappingsViewController:(NJMappingsViewController *)mvc
       canMoveMappingFromIndex:(NSInteger)fromIdx
                       toIndex:(NSInteger)toIdx {
    return fromIdx != toIdx && fromIdx != 0 && toIdx != 0
            && toIdx < (NSInteger)self.ic.mappings.count;
}

- (void)mappingsViewController:(NJMappingsViewController *)mvc
          moveMappingFromIndex:(NSInteger)fromIdx
                       toIndex:(NSInteger)toIdx {
    [mvc beginUpdates];
    [mvc.mappingList moveRowAtIndex:fromIdx toIndex:toIdx];
    [self.ic moveMoveMappingFromIndex:fromIdx toIndex:toIdx];
    [mvc endUpdates];
}

- (BOOL)mappingsViewController:(NJMappingsViewController *)mvc
       canRemoveMappingAtIndex:(NSInteger)idx {
    return idx != 0;
}

- (void)mappingsViewController:(NJMappingsViewController *)mvc
          removeMappingAtIndex:(NSInteger)idx {
    [mvc beginUpdates];
    [mvc removedMappingAtIndex:idx];
    [self.ic removeMappingAtIndex:idx];
    [mvc endUpdates];
}

- (BOOL)mappingsViewController:(NJMappingsViewController *)mvc
          importMappingFromURL:(NSURL *)url
                       atIndex:(NSInteger)index
                         error:(NSError **)error {
    NJMapping *mapping = [NJMapping mappingWithContentsOfURL:url
                                                       error:error];
    if ([[self.ic mappingForKey:mapping.name] hasConflictWith:mapping]) {
        [self promptForMapping:mapping atIndex:index];
    } else if ([self.ic mappingForKey:mapping.name]) {
        [[self.ic mappingForKey:mapping.name] mergeEntriesFrom:mapping];
    } else if (mapping) {
        [self.mvc beginUpdates];
        [self.mvc addedMappingAtIndex:index startEditing:NO];
        [self.ic insertMapping:mapping atIndex:index];
        [self.mvc endUpdates];
    }
    return !!mapping;
}

- (void)mappingsViewController:(NJMappingsViewController *)mvc
                    addMapping:(NJMapping *)mapping {
    [mvc beginUpdates];
    [mvc addedMappingAtIndex:self.ic.mappings.count startEditing:YES];
    [self.ic addMapping:mapping];
    [mvc endUpdates];
    [self.ic activateMapping:mapping];
}

- (void)mappingsViewController:(NJMappingsViewController *)mvc
           choseMappingAtIndex:(NSInteger)idx {
    [self.ic activateMapping:self.ic.mappings[idx]];
}

- (id)deviceViewController:(NJDeviceViewController *)dvc
             elementForUID:(NSString *)uid {
    return [self.ic elementForUID:uid];
}

- (void)loadOutputForInput:(NJInput *)input {
    NJOutput *output = self.ic.currentMapping[input];
    [self.oc loadOutput:output forInput:input];
}

- (void)deviceViewControllerDidSelectNothing:(NJDeviceViewController *)dvc {
    [self loadOutputForInput:nil];
}

- (void)deviceViewController:(NJDeviceViewController *)dvc
             didSelectBranch:(NJInputPathElement *)handler {
    [self loadOutputForInput:dvc.selectedHandler];
}

- (void)deviceViewController:(NJDeviceViewController *)dvc
            didSelectHandler:(NJInputPathElement *)handler {
    [self loadOutputForInput:dvc.selectedHandler];
}

- (void)deviceViewController:(NJDeviceViewController *)dvc
             didSelectDevice:(NJInputPathElement *)device {
    [self loadOutputForInput:dvc.selectedHandler];
}

- (void)inputController:(NJInputController *)ic
           didAddDevice:(NJDevice *)device {
    [self.dvc addedDevice:device atIndex:ic.devices.count - 1];
}

- (void)inputController:(NJInputController *)ic
 didRemoveDeviceAtIndex:(NSInteger)idx {
    [self.dvc removedDeviceAtIndex:idx];
}

- (void)inputControllerDidStartHID:(NJInputController *)ic {
    [self.dvc hidStarted];
    [self updatePermissionWarning];
}

- (void)inputControllerDidStopHID:(NJInputController *)ic {
    [self.dvc hidStopped];
    [self updatePermissionWarning];
}

- (void)inputController:(NJInputController *)ic didInput:(NJInput *)input {
    [self.dvc expandAndSelectItem:input];
    [self loadOutputForInput:input];
    [self.oc focusKey];
}

- (void)inputController:(NJInputController *)ic didError:(NSError *)error {
    [self presentErrorSheet:error];
}

- (NSInteger)numberOfDevicesInDeviceList:(NJDeviceViewController *)dvc {
    return self.ic.devices.count;
}

- (NJDevice *)deviceViewController:(NJDeviceViewController *)dvc
                    deviceForIndex:(NSUInteger)idx {
    return self.ic.devices[idx];
}

- (IBAction)simulatingEventsChanged:(NSButton *)sender {
    self.ic.simulatingEvents = sender.state == NSControlStateValueOn;
    [self updatePermissionWarning];
}

- (void)outputViewController:(NJOutputViewController *)ovc
                   setOutput:(NJOutput *)output
                    forInput:(NJInput *)input {
    self.ic.currentMapping[input] = output;
    [self.ic save];
}

- (NJMapping *)outputViewController:(NJOutputViewController *)ovc
                    mappingForIndex:(NSUInteger)index {
    return self.ic.mappings[index];
}

// MARK: - Permission warning

- (BOOL)inputMonitoringGranted {
    return IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted;
}

- (BOOL)eventPostingGranted {
    return CGPreflightPostEventAccess();
}

- (void)installPermissionWarningButton {
    NSButton *btn = self.simulatingEventsButton;
    if (self.permissionWarningButton || !btn || !btn.superview)
        return;

    NSLog(@"Enjoyable: installing permission warning button next to %@ (superview=%@)",
          btn, NSStringFromClass([btn.superview class]));

    NSRect frame = btn.frame;
    CGFloat size = frame.size.height > 0 ? frame.size.height : 24;
    NSButton *warning = [[NSButton alloc] initWithFrame:
        NSMakeRect(NSMaxX(frame) + 4, NSMinY(frame), size, size)];
    warning.buttonType = NSButtonTypeMomentaryChange;
    warning.bezelStyle = NSBezelStyleRegularSquare;
    warning.bordered = NO;
    warning.title = @"";
    warning.imagePosition = NSImageOnly;
    warning.imageScaling = NSImageScaleProportionallyDown;
    warning.image = [NSImage imageWithSystemSymbolName:@"exclamationmark.triangle.fill"
                                  accessibilityDescription:@"Permission warning"];
    warning.toolTip = @"Fix permissions…";
    warning.target = self;
    warning.action = @selector(permissionWarningClicked:);
    warning.hidden = YES;
    [warning setAutoresizingMask:(btn.autoresizingMask & ~NSViewWidthSizable) | NSViewMinXMargin];

    // The `>` button sits in a tiny NSToolbarItemViewer that clips; add the
    // warning as a subview on top of the `>` button instead so it always renders.
    NSView *host = btn;
    warning.frame = NSMakeRect(btn.bounds.size.width - size + 4, -4, size, size);
    [warning setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];

    host.clipsToBounds = NO;
    if (host.superview)
        host.superview.clipsToBounds = NO;
    [host addSubview:warning];
    [host setNeedsDisplay:YES];
    self.permissionWarningButton = warning;

    NSLog(@"Enjoyable: warning frame=%@ host=%@ hostBounds=%@",
          NSStringFromRect(warning.frame), NSStringFromClass([host class]), NSStringFromRect(host.bounds));

    [self updatePermissionWarning];
}

- (void)updatePermissionWarning {
    if (!self.permissionWarningButton)
        return;
    BOOL inputOK = [self inputMonitoringGranted];
    BOOL postOK = [self eventPostingGranted];
    BOOL shown = !(inputOK && postOK);
    self.permissionWarningButton.hidden = !shown;
    NSLog(@"Enjoyable: permission warning %@ (inputMonitoring=%d eventPosting=%d)",
          shown ? @"shown" : @"hidden", inputOK, postOK);
}

- (void)permissionWarningClicked:(id)sender {
    BOOL inputOK = [self inputMonitoringGranted];
    BOOL postOK = [self eventPostingGranted];

    NSAlert *alert = [[NSAlert alloc] init];
    NSString *panelURL = nil;

    if (!inputOK) {
        // Prioritize Input Monitoring: it breaks the app's initial use.
        alert.messageText = @"Input Monitoring isn't enabled";
        alert.informativeText =
            @"Enjoyable needs Input Monitoring permission to read your controller. "
            @"Enable Enjoyable in System Settings → Privacy & Security → Input Monitoring. "
            @"You'll need to restart Enjoyable after enabling it.";
        panelURL = @"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent";
    } else if (!postOK) {
        // Event posting isn't available, but input is.
        alert.messageText = @"Event posting isn't available";
        alert.informativeText =
            @"Enjoyable can read your controller, but it can't post synthesized "
            @"keypresses or mouse events to other apps. Enable Enjoyable in "
            @"System Settings → Privacy & Security → Accessibility.";
        panelURL = @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility";
    }

    [alert addButtonWithTitle:@"Settings…"];
    [alert addButtonWithTitle:@"OK"];

    if ([alert runModal] == NSAlertFirstButtonReturn && panelURL) {
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:panelURL]];
    }
}

@end
