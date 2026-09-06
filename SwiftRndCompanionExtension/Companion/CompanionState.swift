//
//  CompanionState.swift
//  SwiftRndCompanionExtension
//
//  What the device is doing, what you have kept, and what to send it next.
//
//  The library outlives a session and the session holds a cursor into it —
//  the same split SwiftMIDIcurator makes, for the same reason, and the argument
//  is written out there. A seed library that vanished when you opened a
//  different project would not be a library.
//
//  Two things here are specific to talking to hardware and both are about not
//  claiming more than is known:
//
//  · **The device status is only ever what arrived.** Every field is optional
//    and none is inferred. An unsolicited seed broadcast tells you the seed and
//    nothing else, and showing a stale tempo beside a fresh seed would be a lie.
//  · **Nothing polls.** `unlockAndDump` is the only way to ask, it costs an
//    audible mute, and it is therefore an explicit user action and never a
//    timer. The device broadcasts its seed on its own whenever it changes, which
//    is silent and free — following is the normal mode, asking is the exception.
//

import Foundation
import Carrier

/// The seeds, which outlive any one session.
enum SeedLibrary {
    static let key = "SwiftRndCompanion.seeds"

    /// Where the library is stored. A throwaway suite in the test binary; see
    /// the same note in SwiftMIDIcurator's `ClipLibrary`.
    nonisolated(unsafe) static var defaults: UserDefaults = .standard

    static var seeds: [Seed] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Seed].self, from: data) else {
            return []
        }
        return decoded
    }

    static func write(_ seeds: [Seed]) {
        guard let data = try? JSONEncoder().encode(seeds) else { return }
        defaults.set(data, forKey: key)
    }

    /// Keeps a seed, newest first.
    ///
    /// A seed already in the library is *updated* rather than duplicated — but
    /// only in the fields the device just reported, and never in the marks. The
    /// same seed heard again with a fuller dump should get the fuller dump; it
    /// should not lose what you said about it last time.
    @discardableResult
    static func keep(_ seed: Seed) -> Seed {
        var all = seeds
        guard let index = all.firstIndex(where: { $0.value == seed.value }) else {
            all.insert(seed, at: 0)
            write(all)
            return seed
        }
        var merged = all[index]
        merged.patchMode = seed.patchMode ?? merged.patchMode
        merged.tempoBPM = seed.tempoBPM ?? merged.tempoBPM
        merged.tonic = seed.tonic ?? merged.tonic
        merged.scaleIndex = seed.scaleIndex ?? merged.scaleIndex
        if !seed.engines.isEmpty { merged.engines = seed.engines }
        if !seed.mutedTracks.isEmpty { merged.mutedTracks = seed.mutedTracks }
        all[index] = merged
        write(all)
        return merged
    }

    static func update(_ seed: Seed) {
        var all = seeds
        guard let index = all.firstIndex(where: { $0.id == seed.id }) else { return }
        all[index] = seed
        write(all)
    }

    static func remove(_ id: UUID) {
        write(seeds.filter { $0.id != id })
    }
}

struct CompanionState: Codable, Hashable, Sendable {

    // MARK: - The device
    //
    // Not persisted. What the device is playing right now is a fact about right
    // now, and restoring it from a saved project would be describing a device
    // that may not even be plugged in.

    var status = RndDeviceStatus()
    /// How many frames have arrived that we understood. Zero with a device
    /// attached means the host is not carrying SysEx in — which is the
    /// SwiftRndSysExProbe's question, and the reason that plug-in exists.
    var framesUnderstood = 0
    /// Frames carrying our tag that did not survive. Not zero is a finding.
    var framesDamaged = 0
    var lastError: String?

    // MARK: - What you are doing with them

    var currentSeedID: UUID?
    var pass: Int = 1
    /// Which of the four tracks are silenced right now.
    var mutedTracks: Set<Int> = []

    /// The value in the seed field, as typed. Kept as text rather than as a
    /// number so a half-typed seed is not a parse error every keystroke.
    var seedText: String = ""

    enum CodingKeys: String, CodingKey {
        case currentSeedID, pass, seedText
    }

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currentSeedID = try c.decodeIfPresent(UUID.self, forKey: .currentSeedID)
        pass = try c.decodeIfPresent(Int.self, forKey: .pass) ?? 1
        seedText = try c.decodeIfPresent(String.self, forKey: .seedText) ?? ""
    }

    // MARK: - Reading

    var seeds: [Seed] { SeedLibrary.seeds }

    var currentSeed: Seed? {
        guard let currentSeedID else { return nil }
        return SeedLibrary.seeds.first { $0.id == currentSeedID }
    }

    /// The library in review order — the foundation's order, again, not this
    /// plug-in's: deferred first, then unheard, then settled, then skipped.
    var ordered: [Seed] {
        SeedLibrary.seeds.sorted {
            let left = $0.latestMark?.disposition.reviewPriority ?? TakeDisposition.unmarkedPriority
            let right = $1.latestMark?.disposition.reviewPriority ?? TakeDisposition.unmarkedPriority
            return left != right ? left < right : $0.capturedAt > $1.capturedAt
        }
    }

    var typedSeed: UInt32? { RND.parseSeed(seedText) }

    // MARK: - Listening

    /// Folds arriving frames into the device status.
    ///
    /// Returns true when the *seed* changed, which is the only event worth
    /// reacting to: the device broadcasts a seed frame whenever its seed
    /// changes, and that is the free, silent way to follow it.
    mutating func receive(_ frames: [[UInt8]]) -> Bool {
        let before = status.seed
        for bytes in frames {
            if let message = RND.parse(bytes) {
                status.apply(message)
                framesUnderstood += 1
            } else if RND.hasManufacturerTag(bytes) {
                framesDamaged += 1
            }
            // Anything else is somebody else's SysEx and is not ours to read.
        }
        return status.seed != before && status.seed != nil
    }

    // MARK: - Keeping

    /// Keeps what the device is playing, with whatever it has told us about it.
    ///
    /// Nil when there is no seed yet — you cannot keep a patch nobody has named.
    @discardableResult
    mutating func keepCurrent() -> Seed? {
        guard let value = status.seed else { return nil }
        var seed = Seed(value: value, status: status)
        seed.mutedTracks = mutedTracks.sorted()
        let kept = SeedLibrary.keep(seed)
        currentSeedID = kept.id
        return kept
    }

    mutating func judge(_ disposition: TakeDisposition, seed: Seed) {
        var updated = seed
        updated.marks.append(CurationMark(disposition: disposition, pass: pass))
        SeedLibrary.update(updated)
    }

    mutating func retag(_ tags: [String], seed: Seed) {
        var updated = seed
        updated.tags = Array(Set(tags.map(TagVocabulary.normalize)))
            .filter { !$0.isEmpty }
            .sorted()
        SeedLibrary.update(updated)
    }

    var tagVocabulary: TagVocabulary {
        var vocabulary = TagVocabulary()
        for seed in SeedLibrary.seeds { vocabulary.record(seed.tags) }
        return vocabulary
    }

    // MARK: - What to send

    /// Loads a stored seed, and restores the mutes it was kept with.
    ///
    /// The mutes are part of the judgement — "I liked *this part*" — so recalling
    /// a seed without them would recall something you did not keep.
    mutating func recall(_ seed: Seed) -> [[UInt8]] {
        currentSeedID = seed.id
        seedText = RND.formatSeed(seed.value)
        mutedTracks = Set(seed.mutedTracks)
        var messages = RndCommand.seed(seed.value)
        for track in 0..<RND.maxTracks {
            messages += RndCommand.trackVolume(track, mutedTracks.contains(track) ? 0 : 100)
        }
        return messages
    }

    mutating func setMute(_ track: Int, _ muted: Bool) -> [[UInt8]] {
        if muted { mutedTracks.insert(track) } else { mutedTracks.remove(track) }
        return RndCommand.trackVolume(track, muted ? 0 : 100)
    }

    /// Solo is muting the rest, because the device has no solo and does not need
    /// one — every track has its own volume.
    mutating func solo(_ track: Int) -> [[UInt8]] {
        mutedTracks = Set(0..<RND.maxTracks).subtracting([track])
        return (0..<RND.maxTracks).flatMap {
            RndCommand.trackVolume($0, $0 == track ? 100 : 0)
        }
    }

    mutating func unmuteAll() -> [[UInt8]] {
        mutedTracks.removeAll()
        return (0..<RND.maxTracks).flatMap { RndCommand.trackVolume($0, 100) }
    }
}
