//
//  companion-main.swift
//  SwiftRndCompanion
//
//  What the companion decides, checked without a device.
//
//  **This is the plug-in with the widest gap between what is checked and what
//  matters**, and it is worth saying so at the top rather than in a footnote.
//  Everything below is bytes and bookkeeping. Whether the RND does what these
//  bytes ask is not knowable from here, is not knowable from any test, and is
//  not knowable from any host — only from the hardware. The protocol itself is
//  observed rather than published, so even the bytes are a hypothesis.
//
//  So what these checks are for is the layer where a mistake would be *ours*:
//  a channel off by one, a mute that recalls without its seed, a status field
//  invented rather than reported, a judgement lost when the same seed arrives
//  again with a fuller dump.
//

import Foundation
import Carrier

var failures = 0
var checks = 0

func check(_ what: String, _ passed: Bool, _ detail: String = "") {
    checks += 1
    print("  \(passed ? "PASS" : "FAIL")  \(what)\(detail.isEmpty ? "" : " — \(detail)")")
    if !passed { failures += 1 }
}

let suiteName = "SwiftRndCompanion.tests.\(UUID().uuidString)"
SeedLibrary.defaults = UserDefaults(suiteName: suiteName)!
defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

let capturedSeed: UInt32 = 0xAA442CE7

print("── following the device ───────────────────────────")

var state = CompanionState()
check("nothing is known before anything arrives",
      state.status.seed == nil && state.framesUnderstood == 0)

let changed = state.receive([RND.seedMessage(capturedSeed)])
check("a seed broadcast is a seed change", changed)
check("and the seed is what arrived", state.status.seed == capturedSeed,
      state.status.seed.map(RND.formatSeed) ?? "none")
check("but nothing else is claimed", state.status.tempoBPM == nil
      && state.status.scaleIndex == nil,
      "an unsolicited broadcast says the seed and nothing else")

_ = state.receive([[0xF0, 0x6F, 0x62, 0x78, 0x21, 0x02, 0x7D, 0x00, 0x02, 0x11, 0xF7]])
check("a globals frame fills in what it says", state.status.tempoBPM == 125
      && state.status.tonic == 2 && state.status.scaleIndex == 0x11,
      "\(state.status.tempoBPM ?? 0) BPM, "
      + "\(RND.tonicName(Int(state.status.tonic ?? 0))) "
      + "\(RND.scaleName(Int(state.status.scaleIndex ?? 0)))")

let again = state.receive([RND.seedMessage(capturedSeed)])
check("the same seed arriving again is not a change", !again)

// The damage/foreign distinction, which is the probe's subject and matters here
// too: a companion that counted a mangled frame as understood would show a
// device state assembled from garbage.
var broken = RND.seedMessage(capturedSeed)
broken.removeLast(3)
broken.append(0xF7)
let before = state.framesUnderstood
_ = state.receive([broken])
check("a damaged frame is counted as damage, not as news",
      state.framesDamaged == 1 && state.framesUnderstood == before,
      "\(state.framesDamaged) damaged")
_ = state.receive([[0xF0, 0x41, 0x10, 0x42, 0x12, 0xF7]])
check("and somebody else's SysEx is neither", state.framesDamaged == 1
      && state.framesUnderstood == before)

print("\n── keeping what it is playing ─────────────────────")

SeedLibrary.write([])
var keeping = CompanionState()
check("you cannot keep a patch nobody has named", keeping.keepCurrent() == nil)

_ = keeping.receive([RND.seedMessage(capturedSeed)])
_ = keeping.receive([[0xF0, 0x6F, 0x62, 0x78, 0x21, 0x02, 0x7D, 0x00, 0x02, 0x11, 0xF7]])
_ = keeping.receive([[0xF0, 0x6F, 0x62, 0x78, 0x22, 0x00, 0x00, 0x01, 0x46, 0x4D, 0x00, 0xF7]])
let kept = keeping.keepCurrent()
check("keeping stores the seed", kept?.value == capturedSeed)
check("with what the device reported at the time, not a computation",
      kept?.tempoBPM == 125 && kept?.engines == ["FM"],
      kept?.summary ?? "none")

// The metadata is the part that cannot be recovered: we do not reimplement the
// generator, so a seed kept without a dump is permanently sparser.
let sparse = Seed(value: 0x12345678)
check("a seed kept with no dump is a valid entry, just a sparser one",
      !sparse.hasStatus && sparse.summary.contains("nothing was reported"),
      sparse.summary)

print("\n── the same seed twice ────────────────────────────")

var judging = CompanionState()
judging.judge(.keep, seed: SeedLibrary.seeds.first { $0.value == capturedSeed }!)
var richer = Seed(value: capturedSeed)
richer.mutedTracks = [1, 2]
_ = SeedLibrary.keep(richer)
let merged = SeedLibrary.seeds.filter { $0.value == capturedSeed }
check("the same seed is not stored twice", merged.count == 1, "\(merged.count) entries")
check("a fuller report fills in what it knows", merged.first?.mutedTracks == [1, 2])
check("and what the device said before is not erased by a sparser report",
      merged.first?.tempoBPM == 125 && merged.first?.engines == ["FM"])
check("and — the one that matters — the judgement survives",
      merged.first?.marks.count == 1
      && merged.first?.latestMark?.disposition == .keep,
      "a seed heard again should not lose what you said about it")

print("\n── the voices ─────────────────────────────────────")

var voices = CompanionState()
let muteOne = voices.setMute(1, true)
check("muting a voice is CC7 = 0 on its own channel",
      muteOne == [[0xB2, RND.CC.volume, 0]], "\(muteOne)")
check("and the session remembers which", voices.mutedTracks == [1])

let unmuteOne = voices.setMute(1, false)
check("unmuting is the same control, not a different message",
      unmuteOne.first?[1] == RND.CC.volume && unmuteOne.first?[2] != 0)

let soloed = voices.solo(2)
check("solo is muting the rest, because that is all solo is here",
      voices.mutedTracks == [0, 1, 3], "\(voices.mutedTracks.sorted())")
check("and it addresses all four", soloed.count == RND.maxTracks)
check("with the soloed one loud", soloed[2][2] > 0 && soloed[0][2] == 0)

_ = voices.unmuteAll()
check("all on clears every mute", voices.mutedTracks.isEmpty)

print("\n── recalling one ──────────────────────────────────")

SeedLibrary.write([])
var recalling = CompanionState()
var stored = Seed(value: 0x0FEDCBA9)
stored.mutedTracks = [0, 3]
stored = SeedLibrary.keep(stored)
let messages = recalling.recall(stored)

check("recall sends the seed", messages.first == RND.seedMessage(0x0FEDCBA9))
check("and the mutes it was kept with, because they are part of the judgement",
      recalling.mutedTracks == [0, 3], "\(recalling.mutedTracks.sorted())")
check("addressing every voice, so a recall is not affected by what came before",
      messages.count == 1 + RND.maxTracks, "\(messages.count) messages")
check("silencing exactly the ones that were muted",
      messages[1][2] == 0 && messages[2][2] > 0
      && messages[3][2] > 0 && messages[4][2] == 0)
check("and the seed field shows what was sent",
      recalling.seedText == RND.formatSeed(0x0FEDCBA9), recalling.seedText)

print("\n── the session ────────────────────────────────────")

var session = CompanionState()
session.pass = 4
session.seedText = "0xdeadbeef"
session.currentSeedID = stored.id
_ = session.receive([RND.seedMessage(capturedSeed)])
let encoded = try! JSONEncoder().encode(session)
let restored = try! JSONDecoder().decode(CompanionState.self, from: encoded)
check("the cursor round-trips", restored.pass == 4
      && restored.seedText == "0xdeadbeef" && restored.currentSeedID == stored.id)
check("but what the device was playing does not — that is a fact about right now",
      restored.status.seed == nil,
      "restoring it from a saved project would describe a device that may not be plugged in")
check("and the library is not in the session either",
      !String(data: encoded, encoding: .utf8)!.contains("engines"),
      "\(encoded.count) bytes")

print("\n── every message is one a burst can carry ─────────")

var everything: [[UInt8]] = []
var sender = CompanionState()
everything += RndCommand.seed(capturedSeed)
everything += RndCommand.unlockAndDump()
everything += RndCommand.scale(11)
everything += RndCommand.tonic(7)
everything += sender.solo(0)
everything += sender.recall(stored)
check("all of them", everything.allSatisfy { message in
    if message.first == 0xF0 { return message.last == 0xF7 && message.count >= 3 }
    return (message.count == 2 || message.count == 3) && message[0] & 0x80 != 0
}, "\(everything.count) messages")
check("and none is longer than a kernel slot",
      everything.allSatisfy { $0.count <= 64 },
      "\(everything.map(\.count).max() ?? 0) bytes at most")

print("\n\(failures == 0 ? "all checks passed" : "\(failures) of \(checks) FAILED")")
exit(failures == 0 ? 0 : 1)
