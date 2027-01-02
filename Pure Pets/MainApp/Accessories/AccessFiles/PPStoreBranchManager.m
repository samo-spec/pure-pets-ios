//
//  PPStoreBranchManager.m
//  Pure Pets
//
//  Single source of truth for the active consumer store branch in Pure Pets iOS.
//

#import "PPStoreBranchManager.h"
#import <FirebaseFirestore/FirebaseFirestore.h>
#import "Language.h"

NSString * const PPStoreBranchDidChangeNotification = @"PPStoreBranchDidChangeNotification";

@interface PPStoreBranchManager ()

@property (nonatomic, copy, readwrite) NSString *currentBranchId;
@property (nonatomic, copy, readwrite) NSString *currentBranchNameAr;
@property (nonatomic, copy, readwrite) NSString *currentBranchNameEn;
@property (nonatomic, copy, readwrite) NSString *currentBranchCode;
@property (nonatomic, assign, readwrite) BOOL isConfigLoaded;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> configListener;

@end

@implementation PPStoreBranchManager

+ (instancetype)sharedManager {
    static PPStoreBranchManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[PPStoreBranchManager alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _currentBranchId = @"";
        _currentBranchNameAr = @"";
        _currentBranchNameEn = @"";
        _currentBranchCode = @"";
        _isConfigLoaded = NO;
        [self startObservingStoreBranch];
    }
    return self;
}

- (void)startObservingStoreBranch {
    if (self.configListener) return;

    FIRDocumentReference *docRef = [[[FIRFirestore firestore] collectionWithPath:@"AppConfigCol"] documentWithPath:@"ConsumerStockConfig"];
    __weak typeof(self) weakSelf = self;

    self.configListener = [docRef addSnapshotListenerWithIncludeMetadataChanges:YES listener:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        // A device cache can still contain the previous branch after a switch.
        BOOL confirmed = !error && snapshot.exists && !snapshot.metadata.isFromCache &&
                         !snapshot.metadata.hasPendingWrites;
        NSDictionary *data = confirmed ? snapshot.data : nil;
        NSString *(^field)(NSString *, NSString *) = ^NSString *(NSString *key, NSString *legacy) {
            for (NSString *candidate in @[key, legacy]) {
                id value = data[candidate];
                if (![value isKindOfClass:NSString.class]) continue;
                NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (text.length) return text;
            }
            return @"";
        };
        BOOL ready = confirmed && (!data[@"syncState"] || [data[@"syncState"] isEqual:@"active"]);
        NSString *branchID = ready ? field(@"branchId", @"activeConsumerBranchId") : @"";
        if ([branchID containsString:@"/"] || [@[@".", @".."] containsObject:branchID]) branchID = @"";
        NSString *ar = branchID.length ? field(@"nameAr", @"activeConsumerBranchNameAr") : @"";
        NSString *en = branchID.length ? field(@"nameEn", @"activeConsumerBranchNameEn") : @"";
        NSString *code = branchID.length ? field(@"branchCode", @"activeConsumerBranchCode") : @"";
        BOOL changed = strongSelf.isConfigLoaded != confirmed ||
            ![strongSelf.currentBranchId isEqualToString:branchID] ||
            ![strongSelf.currentBranchNameAr isEqualToString:ar] ||
            ![strongSelf.currentBranchNameEn isEqualToString:en] ||
            ![strongSelf.currentBranchCode isEqualToString:code];
        strongSelf.currentBranchId = branchID;
        strongSelf.currentBranchNameAr = ar;
        strongSelf.currentBranchNameEn = en;
        strongSelf.currentBranchCode = code;
        strongSelf.isConfigLoaded = confirmed;
        if (error) strongSelf.configListener = nil;
        if (changed) {
            [[NSNotificationCenter defaultCenter] postNotificationName:PPStoreBranchDidChangeNotification
                object:strongSelf userInfo:@{@"branchId": branchID, @"nameAr": ar, @"nameEn": en}];
        }
    }];
}

- (void)stopObserving {
    if (self.configListener) {
        [self.configListener remove];
        self.configListener = nil;
    }
}

- (NSString *)localizedCurrentBranchName {
    if ([Language isRTL]) {
        return self.currentBranchNameAr.length ? self.currentBranchNameAr : (self.currentBranchNameEn.length ? self.currentBranchNameEn : self.currentBranchCode);
    } else {
        return self.currentBranchNameEn.length ? self.currentBranchNameEn : (self.currentBranchNameAr.length ? self.currentBranchNameAr : self.currentBranchCode);
    }
}

- (void)dealloc {
    [self stopObserving];
}

@end
