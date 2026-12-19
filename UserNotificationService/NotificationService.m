#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/ExtendedAudioFile.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

static NSString *const PPUserSoundGroup = @"group.com.PB.Pure-Bird.notifications";
static NSString *const PPUserSoundPath = @"/v0/b/pure-pets-49199.firebasestorage.app/o/app-audios%2Fusersapp-sound.mp3";
static NSString *const PPUserFallbackSound = @"user-notification.caf";
static const unsigned long long PPMaximumUserSoundBytes = 8ULL * 1024 * 1024;
static const double PPMaximumNotificationDurationSeconds = 29.5;

static BOOL PPUserSoundMatches(NSString *value, NSString *pattern) {
    return [value isKindOfClass:NSString.class] &&
        [value rangeOfString:pattern options:NSRegularExpressionSearch].location != NSNotFound;
}

// Only the one owner-selected Firebase Storage sound object is accepted. Never fetch an arbitrary push-supplied URL.
static NSURL *PPValidatedUserSoundDownloadURL(id value, NSString *generation) {
    if (![value isKindOfClass:NSString.class] || !PPUserSoundMatches(generation, @"^[0-9]{1,20}$")) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithString:value];
    if (![parts.scheme isEqualToString:@"https"] ||
        ![parts.host isEqualToString:@"firebasestorage.googleapis.com"] ||
        ![parts.percentEncodedPath isEqualToString:PPUserSoundPath] ||
        parts.user || parts.password || parts.port || parts.fragment) {
        return nil;
    }
    NSMutableDictionary<NSString *, NSString *> *query = [NSMutableDictionary dictionary];
    for (NSURLQueryItem *item in parts.queryItems) {
        if (!item.value || query[item.name]) return nil;
        query[item.name] = item.value;
    }
    if (query.count != 3 ||
        ![query[@"alt"] isEqualToString:@"media"] ||
        ![query[@"generation"] isEqualToString:generation] ||
        !PPUserSoundMatches(query[@"token"], @"^[A-Za-z0-9_-]{10,128}$")) {
        return nil;
    }
    return parts.URL;
}

static BOOL PPIsPlayableCAF(NSURL *url) {
    if (!url) return NO;
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:NULL];
    unsigned long long byteCount = [attributes fileSize];
    if (byteCount < 44 || byteCount > PPMaximumUserSoundBytes) return NO;
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:NULL];
    if (!handle) return NO;
    NSData *header = [handle readDataOfLength:4];
    [handle closeFile];
    if (header.length != 4 || memcmp(header.bytes, "caff", 4) != 0) return NO;
    AVAudioFile *audio = [[AVAudioFile alloc] initForReading:url error:NULL];
    if (!audio || audio.fileFormat.sampleRate <= 0 || audio.length <= 0) return NO;
    const AudioStreamBasicDescription *format = audio.fileFormat.streamDescription;
    if (!format || (format->mFormatID != kAudioFormatLinearPCM &&
                    format->mFormatID != kAudioFormatAppleIMA4 &&
                    format->mFormatID != kAudioFormatULaw &&
                    format->mFormatID != kAudioFormatALaw)) {
        return NO;
    }
    double duration = (double)audio.length / audio.fileFormat.sampleRate;
    return isfinite(duration) && duration > 0.0 && duration < 30.0;
}

static NSString *PPInferredAudioExtension(NSURL *url, NSString *mimeType) {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:NULL];
    NSData *header = [handle readDataOfLength:12];
    [handle closeFile];
    if (header.length >= 4) {
        const unsigned char *bytes = (const unsigned char *)header.bytes;
        if (memcmp(bytes, "caff", 4) == 0) return @"caf";
        if (header.length >= 12 && memcmp(bytes, "RIFF", 4) == 0 && memcmp(bytes + 8, "WAVE", 4) == 0) return @"wav";
        if (header.length >= 12 && memcmp(bytes, "FORM", 4) == 0 &&
            (memcmp(bytes + 8, "AIFF", 4) == 0 || memcmp(bytes + 8, "AIFC", 4) == 0)) return @"aiff";
        if (header.length >= 8 && memcmp(bytes + 4, "ftyp", 4) == 0) return @"m4a";
        if (memcmp(bytes, "ID3", 3) == 0 || (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0)) return @"mp3";
    }
    NSString *lowerMime = [mimeType isKindOfClass:NSString.class] ? mimeType.lowercaseString : @"";
    if ([lowerMime containsString:@"wav"]) return @"wav";
    if ([lowerMime containsString:@"aiff"]) return @"aiff";
    if ([lowerMime containsString:@"caf"]) return @"caf";
    if ([lowerMime containsString:@"mp4"] || [lowerMime containsString:@"m4a"] || [lowerMime containsString:@"aac"]) return @"m4a";
    return @"mp3";
}

// Low-memory streaming decode/transcode via AudioToolbox ExtAudioFile so MP3, M4A, WAV, AIFF,
// or CAF uploaded under app-audios/usersapp-sound.mp3 always renders as a <30s Linear PCM .caf
// playable by UNNotificationSound within the Notification Service Extension's 24 MB RAM budget.
static BOOL PPTranscodeToPlayableCAF(NSURL *sourceURL, NSURL *destinationURL) {
    if (!sourceURL || !destinationURL) return NO;
    ExtAudioFileRef inputFile = NULL;
    ExtAudioFileRef outputFile = NULL;
    void *buffer = NULL;
    BOOL success = NO;

    OSStatus status = ExtAudioFileOpenURL((__bridge CFURLRef)sourceURL, &inputFile);
    if (status != noErr || !inputFile) goto cleanup;

    AudioStreamBasicDescription inputASBD;
    memset(&inputASBD, 0, sizeof(inputASBD));
    UInt32 propSize = sizeof(inputASBD);
    status = ExtAudioFileGetProperty(inputFile, kExtAudioFileProperty_FileDataFormat, &propSize, &inputASBD);
    if (status != noErr || !isfinite(inputASBD.mSampleRate) || inputASBD.mSampleRate <= 0.0 ||
        inputASBD.mChannelsPerFrame == 0) {
        goto cleanup;
    }

    double targetSampleRate = fmin(fmax(inputASBD.mSampleRate, 8000.0), 44100.0);
    UInt32 targetChannels = (inputASBD.mChannelsPerFrame >= 2) ? 2 : 1;
    UInt32 bytesPerFrame = 2 * targetChannels;

    AudioStreamBasicDescription outputASBD;
    memset(&outputASBD, 0, sizeof(outputASBD));
    outputASBD.mSampleRate = targetSampleRate;
    outputASBD.mFormatID = kAudioFormatLinearPCM;
    outputASBD.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    outputASBD.mBitsPerChannel = 16;
    outputASBD.mChannelsPerFrame = targetChannels;
    outputASBD.mFramesPerPacket = 1;
    outputASBD.mBytesPerFrame = bytesPerFrame;
    outputASBD.mBytesPerPacket = bytesPerFrame;

    status = ExtAudioFileSetProperty(inputFile, kExtAudioFileProperty_ClientDataFormat, sizeof(outputASBD), &outputASBD);
    if (status != noErr) goto cleanup;

    status = ExtAudioFileCreateWithURL(
        (__bridge CFURLRef)destinationURL,
        kAudioFileCAFType,
        &outputASBD,
        NULL,
        kAudioFileFlags_EraseFile,
        &outputFile
    );
    if (status != noErr || !outputFile) goto cleanup;

    status = ExtAudioFileSetProperty(outputFile, kExtAudioFileProperty_ClientDataFormat, sizeof(outputASBD), &outputASBD);
    if (status != noErr) goto cleanup;

    const UInt32 chunkFrames = 4096;
    const UInt32 bufferBytes = chunkFrames * bytesPerFrame;
    buffer = malloc(bufferBytes);
    if (!buffer) goto cleanup;

    const UInt64 maxFrames = (UInt64)(targetSampleRate * PPMaximumNotificationDurationSeconds);
    UInt64 totalFramesWritten = 0;

    while (totalFramesWritten < maxFrames) {
        UInt64 remaining = maxFrames - totalFramesWritten;
        UInt32 framesToRead = (remaining < chunkFrames) ? (UInt32)remaining : chunkFrames;
        AudioBufferList bufferList;
        bufferList.mNumberBuffers = 1;
        bufferList.mBuffers[0].mNumberChannels = targetChannels;
        bufferList.mBuffers[0].mDataByteSize = framesToRead * bytesPerFrame;
        bufferList.mBuffers[0].mData = buffer;

        UInt32 framesRead = framesToRead;
        status = ExtAudioFileRead(inputFile, &framesRead, &bufferList);
        if (status != noErr) goto cleanup;
        if (framesRead == 0) break;

        bufferList.mBuffers[0].mDataByteSize = framesRead * bytesPerFrame;
        status = ExtAudioFileWrite(outputFile, framesRead, &bufferList);
        if (status != noErr) goto cleanup;
        totalFramesWritten += framesRead;
    }

    success = (totalFramesWritten > 0);

cleanup:
    if (buffer) free(buffer);
    if (outputFile) ExtAudioFileDispose(outputFile);
    if (inputFile) ExtAudioFileDispose(inputFile);
    if (!success) {
        [NSFileManager.defaultManager removeItemAtURL:destinationURL error:NULL];
    }
    return success;
}

@interface UserNotificationService : UNNotificationServiceExtension <NSURLSessionTaskDelegate>
@property (nonatomic, copy) void (^handler)(UNNotificationContent *);
@property (nonatomic, strong) UNMutableNotificationContent *content;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@end

@implementation UserNotificationService

- (void)finishWithSoundFileName:(NSString *)soundFileName {
    void (^handler)(UNNotificationContent *) = nil;
    UNNotificationContent *deliveredContent = nil;
    @synchronized (self) {
        if (!self.handler) return;
        handler = self.handler;
        self.handler = nil;
        if (soundFileName.length > 0) {
            self.content.sound = [UNNotificationSound soundNamed:soundFileName];
        }
        deliveredContent = [self.content copy];
        [self.task cancel];
        [self.session invalidateAndCancel];
        self.task = nil;
        self.session = nil;
    }
    if (handler && deliveredContent) {
        handler(deliveredContent);
    }
}

- (void)didReceiveNotificationRequest:(UNNotificationRequest *)request
                   withContentHandler:(void (^)(UNNotificationContent *))contentHandler {
    self.handler = contentHandler;
    self.content = [request.content mutableCopy];
    NSDictionary *info = self.content.userInfo;
    if (![info[@"targetApp"] isEqual:@"user_ios"] || ![info[@"schemaVersion"] isEqual:@"2"]) {
        [self finishWithSoundFileName:nil];
        return;
    }

    self.content.sound = [UNNotificationSound soundNamed:PPUserFallbackSound];
    NSString *generation = info[@"userAppSoundGeneration"];
    NSURL *downloadURL = PPValidatedUserSoundDownloadURL(info[@"userAppSoundURL"], generation);
    NSURL *group = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:PPUserSoundGroup];
    if (!downloadURL || !group) {
        [self finishWithSoundFileName:PPUserFallbackSound];
        return;
    }

    NSURL *directory = [group URLByAppendingPathComponent:@"Library/Sounds" isDirectory:YES];
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm createDirectoryAtURL:directory
      withIntermediateDirectories:YES
                       attributes:@{NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication}
                            error:NULL]) {
        [self finishWithSoundFileName:PPUserFallbackSound];
        return;
    }

    NSString *fileName = [NSString stringWithFormat:@"usersapp_sound_%@.caf", generation];
    NSURL *cachedFile = [directory URLByAppendingPathComponent:fileName];
    if (PPIsPlayableCAF(cachedFile)) {
        [self finishWithSoundFileName:fileName];
        return;
    }

    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.URLCache = nil;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.timeoutIntervalForRequest = 6;
    config.timeoutIntervalForResource = 8;
    self.session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
    NSMutableURLRequest *download = [NSMutableURLRequest requestWithURL:downloadURL
                                                            cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                        timeoutInterval:6];
    [download setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];

    __weak typeof(self) weakSelf = self;
    self.task = [self.session downloadTaskWithRequest:download completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;

        NSHTTPURLResponse *httpResponse = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        NSDictionary *downloadAttrs = location ? [fm attributesOfItemAtPath:location.path error:NULL] : nil;
        unsigned long long downloadBytes = [downloadAttrs fileSize];

        if (error || !httpResponse || httpResponse.statusCode != 200 ||
            ![PPValidatedUserSoundDownloadURL(httpResponse.URL.absoluteString, generation) isEqual:downloadURL] ||
            downloadBytes == 0 || downloadBytes > PPMaximumUserSoundBytes) {
            [strongSelf finishWithSoundFileName:PPUserFallbackSound];
            return;
        }

        NSString *extension = PPInferredAudioExtension(location, httpResponse.MIMEType);
        NSString *tempToken = [NSUUID UUID].UUIDString;
        NSURL *typedInputURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"usersapp_dl_%@.%@", tempToken, extension]]];
        NSURL *stagedCAFURL = [directory URLByAppendingPathComponent:
            [NSString stringWithFormat:@".usersapp_stage_%@.caf", tempToken]];

        [fm removeItemAtURL:typedInputURL error:NULL];
        if (![fm moveItemAtURL:location toURL:typedInputURL error:NULL]) {
            [strongSelf finishWithSoundFileName:PPUserFallbackSound];
            return;
        }

        BOOL prepared = NO;
        if ([extension isEqualToString:@"caf"] && PPIsPlayableCAF(typedInputURL)) {
            [fm removeItemAtURL:stagedCAFURL error:NULL];
            prepared = [fm moveItemAtURL:typedInputURL toURL:stagedCAFURL error:NULL];
        } else {
            prepared = PPTranscodeToPlayableCAF(typedInputURL, stagedCAFURL);
            [fm removeItemAtURL:typedInputURL error:NULL];
        }

        if (!prepared || !PPIsPlayableCAF(stagedCAFURL)) {
            [fm removeItemAtURL:stagedCAFURL error:NULL];
            [strongSelf finishWithSoundFileName:PPUserFallbackSound];
            return;
        }

        // The filename includes the immutable Storage generation; concurrent deliveries cannot overwrite another version.
        if (!PPIsPlayableCAF(cachedFile)) {
            if ([fm fileExistsAtPath:cachedFile.path]) [fm removeItemAtURL:cachedFile error:NULL];
            if (![fm moveItemAtURL:stagedCAFURL toURL:cachedFile error:NULL] && !PPIsPlayableCAF(cachedFile)) {
                [fm removeItemAtURL:stagedCAFURL error:NULL];
                [strongSelf finishWithSoundFileName:PPUserFallbackSound];
                return;
            }
        } else {
            [fm removeItemAtURL:stagedCAFURL error:NULL];
        }

        [fm setAttributes:@{NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication}
             ofItemAtPath:cachedFile.path
                    error:NULL];

        if (!PPIsPlayableCAF(cachedFile)) {
            [strongSelf finishWithSoundFileName:PPUserFallbackSound];
            return;
        }

        [strongSelf finishWithSoundFileName:fileName];

        // Retain recent generations for concurrent/delayed notifications, and discard old cache files.
        for (NSURL *cached in [fm contentsOfDirectoryAtURL:directory
                                includingPropertiesForKeys:@[NSURLContentModificationDateKey]
                                                   options:0
                                                     error:NULL]) {
            if ([cached isEqual:cachedFile] ||
                !PPUserSoundMatches(cached.lastPathComponent, @"^usersapp_sound_[0-9]{1,20}\\.caf$")) {
                continue;
            }
            id modified = nil;
            [cached getResourceValue:&modified forKey:NSURLContentModificationDateKey error:NULL];
            if ([modified isKindOfClass:NSDate.class] && [modified timeIntervalSinceNow] < -7 * 24 * 3600) {
                [fm removeItemAtURL:cached error:NULL];
            }
        }
    }];
    [self.task resume];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(9 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf finishWithSoundFileName:PPUserFallbackSound];
    });
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest *))completionHandler {
    // Do not permit bearer-token URLs to redirect to another host.
    completionHandler(nil);
}

- (void)serviceExtensionTimeWillExpire {
    [self finishWithSoundFileName:nil];
}

@end
