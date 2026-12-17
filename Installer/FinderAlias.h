#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>

// Finder's icon view expects a classic AliasRecord, not a URL bookmark.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static inline NSData * _Nullable backgroundAlias(NSString * _Nonnull path) {
    FSRef ref;
    AliasHandle alias;
    if (FSPathMakeRef((const UInt8 *)path.fileSystemRepresentation, &ref, NULL) != noErr ||
        FSNewAlias(NULL, &ref, &alias) != noErr) return nil;
    NSData *data = [NSData dataWithBytes:*alias length:GetAliasSize(alias)];
    DisposeHandle((Handle)alias);
    return data;
}

static inline NSData * _Nullable backgroundBookmark(NSData * _Nonnull alias) {
    return CFBridgingRelease(CFURLCreateBookmarkDataFromAliasRecord(NULL, (__bridge CFDataRef)alias));
}
#pragma clang diagnostic pop
