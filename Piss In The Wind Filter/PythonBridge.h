//
//  PythonBridge.h
//  Piss In The Wind Filter
//
//  Thin Objective-C wrapper around the embedded CPython interpreter that
//  runs app/ios_filters.py (itself adapted from pissinthewind.py and
//  pissinthewind(deluxe).py).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const PythonBridgeErrorDomain;

@interface PythonBridge : NSObject

/// Starts the embedded interpreter and imports ios_filters. Safe to call
/// more than once; only the first call does any work.
+ (BOOL)startWithError:(NSError **)error;

/// Calls ios_filters.<filterName>(rgb, width, height, **params) and returns
/// the raw RGB bytes it produces. filterName must be "run_pixelated_kisses"
/// or "run_deluxe". params values are passed as Python floats.
+ (nullable NSData *)applyFilter:(NSString *)filterName
                              rgb:(NSData *)rgbData
                            width:(NSInteger)width
                           height:(NSInteger)height
                           params:(NSDictionary<NSString *, NSNumber *> *)params
                            error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
