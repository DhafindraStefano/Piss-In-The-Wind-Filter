//
//  PythonRuntime.swift
//  Piss In The Wind Filter
//
//  Swift-friendly async wrapper around the PythonBridge Obj-C shim, which
//  embeds CPython and calls into app/ios_filters.py.
//

import Foundation

enum PythonRuntime {
    private static let queue = DispatchQueue(label: "com.pissinthewindfilter.python")
    private static var started = false

    static func apply(function: String, rgb: Data, width: Int, height: Int, params: [String: Double]) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    if !started {
                        try PythonBridge.start()
                        started = true
                    }
                    let numberParams = params.mapValues { NSNumber(value: $0) }
                    let result = try PythonBridge.applyFilter(function, rgb: rgb, width: width, height: height, params: numberParams)
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
