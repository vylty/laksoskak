#import <Foundation/Foundation.h>

extern int extract(NSString* fileToExtract, NSString* extractionPath, NSProgress* progress);
// LC-COMBINED: for files from strangers: no path escapes, and a size cap.
extern int extractUntrusted(NSString* fileToExtract, NSString* extractionPath, long long maxBytes);
