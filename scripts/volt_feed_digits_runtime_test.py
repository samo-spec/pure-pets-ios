from pathlib import Path
import os,subprocess as sp,sys,hashlib,tempfile
root=Path.cwd()
d=Path(os.environ.get('TMPDIR','/tmp'))
src=Path(sys.argv[1]) if len(sys.argv)>1 else root/'Pure Pets/MainApp/NewChats/helpers/PPChatsFunc.m'
s=src.read_text()
a=s.index('+ (NSString *)pp_forceLatinDigits:(NSString *)input')
b=s.index('\n}',a)+2
method=s[a:b]
expected=r'''
+ (NSString *)reference:(NSString *)input {
    if (!input.length) return input;
    NSMutableString *result = [input mutableCopy];
    // Preserve NSString's original composed-character matching for combined marks.
    for (NSUInteger i=0;i<20;i++) {
        unichar c = (i<10 ? 0x0660 : 0x06F0) + (i % 10);
        NSString *digit = [NSString stringWithCharacters:&c length:1];
        NSString *value = [NSString stringWithFormat:@"%u", (unsigned)(i % 10)];
        [result replaceOccurrencesOfString:digit withString:value options:0 range:NSMakeRange(0,result.length)];
    }
    return [result copy];
}
'''
fixture=r'''#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
@interface CurrencyDigits : NSObject
@end
@implementation CurrencyDigits
''' +method+expected+r'''
@end
int main(void) {
    @autoreleasepool {
        NSArray *values = @[@"", @"QAR 123.45", @"٠١٢٣٤٥٦٧٨٩", @"۰۱۲۳۴۵۶۷۸۹",
            @"ر.ق ‎٧.٨٠", @" ١۰–۲‍۳ 5 🐕‍🦺", @"abc٢0x\u200f١٣👌🏾", @"12\u20e3\u20ac", @"𝟙②七९५"];
        NSCAssert([CurrencyDigits pp_forceLatinDigits:nil] == nil, @"nil");
        dispatch_apply(10,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(size_t idx) {
            @autoreleasepool {
                for (NSString *l in values) for (NSString *r in values) {
                    NSMutableString *sample=[[l stringByAppendingString:r] mutableCopy];
                    NSString *ref=[CurrencyDigits reference:sample];
                    NSString *actual=[CurrencyDigits pp_forceLatinDigits:sample];
                    if (![actual isEqualToString:ref]) { fprintf(stderr,"Fixture mismatch\n");exit(1); }
                    if (sample.length) {
                        [sample appendString:@"x"];
                        NSCAssert([actual isEqualToString:ref], @"aliased mutable input");
                    }
                }
            }
        });
        puts("PASS nil, empty, mutation, bidi, mixed Arabic-Indic, Persian, Latin and unrelated Unicode across 10 workers");
        volatile NSInteger result=0;
        for (int cycle=0;cycle<8;cycle++){
            @autoreleasepool {
                NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;
                for(int i=0;i<1000;i++) result+=[CurrencyDigits pp_forceLatinDigits:@"QAR 1,235.50"].length;
                printf("%.6f\n", (NSProcessInfo.processInfo.systemUptime-t)*1000);
            }
        }
    }
    return 0;
}
'''
with tempfile.TemporaryDirectory(dir=d) as tmp:
    out=Path(tmp)/'digits'
    sp.run(['clang','-O2','-fobjc-arc','-fblocks','-framework','Foundation','-x','objective-c','-','-o',str(out)],input=fixture,text=True,check=True)
    sp.run([out],check=True,timeout=45)
