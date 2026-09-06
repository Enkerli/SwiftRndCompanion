//
//  Seed.swift
//  SwiftRndCompanionExtension
//
//  A patch seed you kept, and what the device said while it was playing.
//
//  The one thing worth understanding about this type: **nothing here is
//  computed.** We do not reimplement the RND's generator, so a seed's musical
//  metadata is whatever the hardware reported while that seed was up. The
//  library is populated by *listening*, not by analysis — which is why every
//  status field is optional and why a seed captured without a full dump is a
//  valid entry rather than a broken one.
//
//  That makes this the one plug-in in the suite whose library items cannot be
//  re-derived. A MelGen take can be regenerated from its settings; a clip in the
//  curator is a file that still exists. A seed's tempo and engines exist only
//  because somebody was listening when the device said them.
//
//  Curation is the suite's, not this plug-in's. The JUCE build rates a seed
//  unrated / keep / pass, which is the three-way collapse `TakeDisposition`
//  exists to refuse — a seed passed on the first sweep and kept on the third is
//  a disagreement, and it is the most interesting thing in the record.
//

import Foundation
import Carrier

struct Seed: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var value: UInt32
    var capturedAt: Date = Date()
    var title: String = ""

    // ── What the device said, when it said anything ─────────────────────────

    var patchMode: UInt8?
    /// What the device reports. See the caveat in `RndProtocol.swift`: a capture
    /// at 125 BPM had a pulse that does not divide evenly into it, so this is
    /// "what the device says" and not a number to drive a clock from.
    var tempoBPM: UInt16?
    var tonic: UInt8?
    var scaleIndex: UInt8?
    /// In track order, as reported.
    var engines: [String] = []

    var hasStatus: Bool { tempoBPM != nil || scaleIndex != nil || !engines.isEmpty }

    /// Which of the four voices you silenced for this seed.
    ///
    /// A seed is often worth keeping for one of its four voices, and recording
    /// which ones were muted is the difference between "I liked this" and "I
    /// liked *this part* of this". The device gives every track its own volume,
    /// so muting is CC7 = 0 on its channel — the capability was in the protocol
    /// long before anything used it.
    var mutedTracks: [Int] = []

    // ── What you said about it ──────────────────────────────────────────────

    var marks: [CurationMark] = []
    var tags: [String] = []

    var latestMark: CurationMark? {
        marks.max { ($0.pass, $0.date) < ($1.pass, $1.date) }
    }

    func mark(onPass pass: Int) -> CurationMark? {
        marks.filter { $0.pass == pass }.max { $0.date < $1.date }
    }

    var displayName: String {
        title.isEmpty ? RND.formatSeed(value) : title
    }

    var summary: String {
        var parts: [String] = []
        if let tonic, let scaleIndex {
            parts.append("\(RND.tonicName(Int(tonic))) \(RND.scaleName(Int(scaleIndex)))")
        }
        if let tempoBPM { parts.append("\(tempoBPM) BPM as reported") }
        if !engines.isEmpty { parts.append(engines.joined(separator: ", ")) }
        if !mutedTracks.isEmpty {
            parts.append("\(mutedTracks.count) track\(mutedTracks.count == 1 ? "" : "s") muted")
        }
        return parts.isEmpty ? "nothing was reported while this was playing"
                             : parts.joined(separator: " · ")
    }

    init(value: UInt32, status: RndDeviceStatus? = nil) {
        self.value = value
        if let status {
            patchMode = status.patchMode
            tempoBPM = status.tempoBPM
            tonic = status.tonic
            scaleIndex = status.scaleIndex
            engines = status.engines.map(\.name)
        }
    }

    init(id: UUID = UUID(), value: UInt32, capturedAt: Date = Date(), title: String = "",
         patchMode: UInt8? = nil, tempoBPM: UInt16? = nil, tonic: UInt8? = nil,
         scaleIndex: UInt8? = nil, engines: [String] = [], mutedTracks: [Int] = [],
         marks: [CurationMark] = [], tags: [String] = []) {
        self.id = id
        self.value = value
        self.capturedAt = capturedAt
        self.title = title
        self.patchMode = patchMode
        self.tempoBPM = tempoBPM
        self.tonic = tonic
        self.scaleIndex = scaleIndex
        self.engines = engines
        self.mutedTracks = mutedTracks
        self.marks = marks
        self.tags = tags
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        value = try c.decodeIfPresent(UInt32.self, forKey: .value) ?? 0
        capturedAt = try c.decodeIfPresent(Date.self, forKey: .capturedAt) ?? Date()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        patchMode = try c.decodeIfPresent(UInt8.self, forKey: .patchMode)
        tempoBPM = try c.decodeIfPresent(UInt16.self, forKey: .tempoBPM)
        tonic = try c.decodeIfPresent(UInt8.self, forKey: .tonic)
        scaleIndex = try c.decodeIfPresent(UInt8.self, forKey: .scaleIndex)
        engines = try c.decodeIfPresent([String].self, forKey: .engines) ?? []
        mutedTracks = try c.decodeIfPresent([Int].self, forKey: .mutedTracks) ?? []
        marks = try c.decodeIfPresent([CurationMark].self, forKey: .marks) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
    }
}
