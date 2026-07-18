//
//  Piss_In_The_Wind_FilterTests.swift
//  Piss In The Wind FilterTests
//
//  Created by Dhafindra Razaqa Stefano on 15/07/26.
//

import XCTest
@testable import Piss_In_The_Wind_Filter

final class Piss_In_The_Wind_FilterTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // Any test you write for XCTest can be annotated as throws and async.
        // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
        // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions afterwards.
        // XCTest Documentation
        // https://developer.apple.com/documentation/xctest
    }

    private func makeTestRGB(width: Int, height: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: width * height * 3)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 3
                bytes[i] = UInt8((x * 255) / max(width - 1, 1))
                bytes[i + 1] = UInt8((y * 255) / max(height - 1, 1))
                bytes[i + 2] = 128
            }
        }
        return Data(bytes)
    }

    func testPixelatedKissesRunsThroughEmbeddedPython() async throws {
        let w = 48, h = 32
        let rgb = makeTestRGB(width: w, height: h)
        let result = try await PythonRuntime.apply(
            function: FilterKind.pixelatedKisses.functionName,
            rgb: rgb, width: w, height: h,
            params: FilterKind.pixelatedKisses.defaultParamValues()
        )
        XCTAssertEqual(result.count, w * h * 3)
    }

    func testDeluxeRunsThroughEmbeddedPython() async throws {
        let w = 48, h = 32
        let rgb = makeTestRGB(width: w, height: h)
        let result = try await PythonRuntime.apply(
            function: FilterKind.deluxe.functionName,
            rgb: rgb, width: w, height: h,
            params: FilterKind.deluxe.defaultParamValues()
        )
        XCTAssertEqual(result.count, w * h * 3)
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}
