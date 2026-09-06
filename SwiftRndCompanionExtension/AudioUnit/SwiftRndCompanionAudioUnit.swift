//
//  SwiftRndCompanionAudioUnit.swift
//  SwiftRndCompanionExtension
//
//  The companion's half of the audio unit: send to the device, hear back.
//
//  Seventh plug-in, and the second whose material comes from outside. The
//  curator reads files; this one talks to a synth. Both go through the shell,
//  and this one uses the half of it the curator does not: `sendBurst` and
//  `drainSysEx`.
//
//  `fullState` persists the *cursor* — which seed you were looking at, which
//  pass, what is in the seed field — and deliberately not the device status.
//  What the RND is playing is a fact about right now; restoring it from a saved
//  project would describe a device that may not be plugged in.
//

import AVFoundation
import Carrier
import Shell

public final class SwiftRndCompanionAudioUnit: PluginAudioUnit, @unchecked Sendable {

    private let stateLock = NSLock()
    private var _state = CompanionState()

    var state: CompanionState { stateLock.withLock { _state } }

    /// Applies a change and sends whatever it produced.
    ///
    /// One entry point rather than a method per command, because every action in
    /// this plug-in has the same shape: mutate the session, get back bytes, send
    /// them. A command that forgot to send would be a control that did nothing,
    /// which is the failure GAPS.md draws a line under.
    @discardableResult
    func perform(_ change: (inout CompanionState) -> [[UInt8]]) -> CompanionState {
        stateLock.withLock {
            let messages = change(&_state)
            if !messages.isEmpty {
                let refused = sendBurst(messages)
                if !refused.isEmpty {
                    _state.lastError = "\(refused.count) message(s) did not fit a burst"
                }
            }
            return _state
        }
    }

    /// Applies a change that sends nothing.
    @discardableResult
    func update(_ change: (inout CompanionState) -> Void) -> CompanionState {
        stateLock.withLock {
            change(&_state)
            return _state
        }
    }

    /// Everything the device has said since the last call.
    ///
    /// Polled by the view. The render thread's only job is to put frames in a
    /// ring; it must not call anybody.
    @discardableResult
    func listen() -> CompanionState {
        let frames = drainSysEx()
        return stateLock.withLock {
            if !frames.isEmpty { _ = _state.receive(frames) }
            return _state
        }
    }

    private static let stateKey = "SwiftRndCompanion.sessionState"

    public override var fullState: [String: Any]? {
        get {
            var dictionary = super.fullState ?? [:]
            if let data = try? JSONEncoder().encode(state) {
                dictionary[Self.stateKey] = data
            }
            return dictionary
        }
        set {
            super.fullState = newValue
            guard let data = newValue?[Self.stateKey] as? Data,
                  let restored = try? JSONDecoder().decode(CompanionState.self, from: data) else {
                return
            }
            stateLock.withLock { _state = restored }
        }
    }

    public override var fullStateForDocument: [String: Any]? {
        get { fullState }
        set { fullState = newValue }
    }
}
