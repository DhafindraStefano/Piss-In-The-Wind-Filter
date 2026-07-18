//
//  FilterKind.swift
//  Piss In The Wind Filter
//

import Foundation

struct FilterParam: Identifiable {
    let key: String
    let label: String
    let range: ClosedRange<Double>
    let defaultValue: Double
    /// UI-displayed value = model value * displayScale. Lets a 0-1 model
    /// range (e.g. halation strength) show as a whole-number 0-100 slider
    /// while the value sent to the filter stays fractional.
    var displayScale: Double = 1
    var id: String { key }

    var displayRange: ClosedRange<Double> {
        (range.lowerBound * displayScale).rounded()...(range.upperBound * displayScale).rounded()
    }

    func displayValue(_ modelValue: Double) -> Double {
        (modelValue * displayScale).rounded()
    }

    func modelValue(fromDisplay displayValue: Double) -> Double {
        displayValue.rounded() / displayScale
    }
}

enum FilterKind: String, CaseIterable, Identifiable {
    case pixelatedKisses = "Pixelated Kisses"
    case deluxe = "Deluxe"

    var id: String { rawValue }

    /// The ios_filters.py entry point this filter calls.
    var functionName: String {
        switch self {
        case .pixelatedKisses: return "run_pixelated_kisses"
        case .deluxe: return "run_deluxe"
        }
    }

    var params: [FilterParam] {
        switch self {
        case .pixelatedKisses:
            return [
                FilterParam(key: "noise_intensity", label: "Noise", range: 0...60, defaultValue: 25),
                FilterParam(key: "midtone_pos", label: "Warm Gray", range: 1...254, defaultValue: 75),
            ]
        case .deluxe:
            return [
                FilterParam(key: "grain_intensity", label: "Grain", range: 0...50, defaultValue: 24),
                FilterParam(key: "blur_radius", label: "Blur", range: 0...6, defaultValue: 2),
                FilterParam(key: "chromatic_shift", label: "Chromatic Shift", range: 0...8, defaultValue: 2),
                FilterParam(key: "halation_strength", label: "Halation", range: 0...1, defaultValue: 0.2, displayScale: 100),
                FilterParam(key: "stop1_pos", label: "Dark Maroon", range: 1...254, defaultValue: 38),
                FilterParam(key: "stop2_pos", label: "Crimson Red", range: 1...254, defaultValue: 89),
                FilterParam(key: "stop3_pos", label: "Teal", range: 1...254, defaultValue: 108),
                FilterParam(key: "stop4_pos", label: "Turquoise", range: 1...254, defaultValue: 166),
                FilterParam(key: "stop5_pos", label: "Olive Green", range: 1...254, defaultValue: 204),
            ]
        }
    }

    func defaultParamValues() -> [String: Double] {
        params.reduce(into: [String: Double]()) { $0[$1.key] = $1.defaultValue }
    }
}
