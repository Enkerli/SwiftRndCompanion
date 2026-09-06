//
//  Parameters.swift
//  SwiftRndCompanionExtension
//
//  No parameters, and this one is a real decision rather than an empty default.
//
//  Every control here is a message to a piece of hardware. Making one
//  host-automatable would mean a project that changes somebody's synth when the
//  playhead passes bar 17 — including the ones that **lock on the device**:
//  scale and tonic cannot be cleared by anything in the observed vocabulary,
//  only by a power cycle. An automation lane that could set them would be an
//  automation lane that could put a device into a state the plug-in cannot undo.
//
//  Volume and reverb are the two that could be automated safely, and they are
//  left out until somebody asks, because two automatable controls beside six
//  that cannot be would read as an oversight rather than as a decision.
//
//  The kernel's three — playMelody, playbackDirection, hostSync — all act on a
//  sequence, and this plug-in never commits one.
//

import AudioToolbox
import Foundation
import Kernel
import Shell

// A quantizer has no transport, so it declares no transport parameters.
//
// This tree held `playMelody`, `playbackDirection` and `hostSync` until
// 2026-09, inherited by being scaffolded from a plug-in that schedules notes.
// The kernel acts on all three inside `processMelody`, and this plug-in never
// commits a sequence — so a host showed three automatable controls that did
// nothing at all. A missing control is a gap; a control that lies is a bug, and
// GAPS.md in the foundation draws that line.
//
// Empty rather than replaced. Making "fold on/off" host-automatable is a real
// feature and is listed as one; inventing it here to avoid an empty tree would
// be exactly the overload the MVP strategy exists to prevent.
let SwiftRndCompanionParameterSpecs = ParameterTreeSpec {
    ParameterGroupSpec(identifier: "global", name: "Global") {
    }
}

extension ParameterSpec {
    init(
        address: PluginParameterAddress,
        identifier: String,
        name: String,
        units: AudioUnitParameterUnit,
        valueRange: ClosedRange<AUValue>,
        defaultValue: AUValue,
        unitName: String? = nil,
        flags: AudioUnitParameterOptions = [AudioUnitParameterOptions.flag_IsWritable, AudioUnitParameterOptions.flag_IsReadable],
        valueStrings: [String]? = nil,
        dependentParameters: [NSNumber]? = nil
    ) {
        self.init(address: address.rawValue,
                  identifier: identifier,
                  name: name,
                  units: units,
                  valueRange: valueRange,
                  defaultValue: defaultValue,
                  unitName: unitName,
                  flags: flags,
                  valueStrings: valueStrings,
                  dependentParameters: dependentParameters)
    }
}
