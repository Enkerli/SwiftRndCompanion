# SwiftRndCompanion

> **Status, December 2026: parked and archived.** SwiftRndCompanion tried following a Cymaforma RND Synth, sending it seeds and keeping the ones worth keeping. As this README says, it was never run against the hardware. The companion continues in [rnd-companion](https://github.com/Enkerli/rnd-companion). The Swift line (`enkerli-swift` and the plugins built on it) was written on 5 and 6 September 2026 and parked on 13 December 2026, while the suite's plugin work went on in its JUCE and DPF builds. The repository itself doesn't record why work stopped after September.

An iOS/macOS **AUv3 MIDI processor** (`aumi RnCo`) that follows a
[Cymaforma RND Synth](https://www.cymaforma.com/rnd-synth), sends it patch
seeds, and keeps a curated library of the ones worth remembering.

The seventh plug-in on
[`enkerli-swift`](https://github.com/Enkerli/enkerli-swift), and the one whose
gap between "checked" and "known" is widest.

## Read this before anything else

**This has never been run against the hardware.** Its suite checks bytes and
bookkeeping; whether the RND does what those bytes ask is not knowable from a
test, from a host, or from anywhere except a device on a desk. The protocol
itself is *observed, not published* — it comes from the Seed Lab web app's client
code and a capture taken off real hardware — and a firmware update can invalidate
any of it.

Nothing in this plug-in should be presented to anyone as certain.

## What it does

**Follows.** The device broadcasts a seed frame whenever its seed changes, which
is silent and free, so following is the normal mode. Everything shown is what
arrived: an unsolicited broadcast says the seed and nothing else, and an absent
tempo reads as absent rather than as a stale number beside a fresh seed.

**Asks, once, when you press the button.** `unlock` is the only known way to
poll and it costs an audible mute — so it is a control, never a timer.

**Sends.** A seed over SysEx, a scale over CC9, a tonic as a *note*. Three
message types in one burst, which is why the shared kernel's burst carries
messages rather than only SysEx.

**Mutes and solos the four voices.** The device gives each track its own volume,
so muting is CC7 = 0 on its channel and solo is muting the rest — there is no
mute message and no solo message, because the device does not need either. That
capability was in the protocol long before anything exposed it.

**Keeps seeds, with what the device said at the time.** This is the part that
matters most and is easiest to underrate: we do **not** reimplement the RND's
generator, so a seed's tempo, tonic, scale and engine names exist *only* because
somebody was listening when the device reported them. A MelGen take can be
regenerated; a curator's clip is a file that still exists. A seed's metadata
cannot be recovered later at all.

**Curates in passes, not ratings.** The JUCE build rates a seed unrated / keep /
pass. This uses the suite's `TakeDisposition` — seven answers, none terminal,
each belonging to a pass — because a seed passed on the first sweep and kept on
the third is a disagreement, and that disagreement is the most interesting thing
in the record.

Recalling a seed also restores the voices it was kept with. "I liked this" and
"I liked *this part* of this" are different, and the mutes are which one you
meant.

## Two warnings the interface carries itself

- **Scale and tonic lock on the device.** After setting either, the same seed
  produces different engines, and nothing in the observed vocabulary clears the
  lock — only a power cycle is known to. The controls say so on screen, before
  they are touched.
- **Nothing arriving is a finding.** If a device is attached and no frames are
  understood, the host may not be carrying SysEx inward — which is exactly the
  question
  [SwiftRndSysExProbe](https://github.com/Enkerli/SwiftRndSysExProbe) exists to
  answer, and why that plug-in was built first.

## Not the JUCE build

The JUCE companion is `aumi Rndc` — this one is deliberately a different code
and a different bundle identifier, so the two can be installed side by side. It
also has two transports, a WebView interface from the monorepo, and a library in
the suite's interchange format. This one has one transport, one screen, and a
library only it can read. Those are the top three rows of the register.

## Verifying

```bash
Scripts/verify.sh              # all suites
Scripts/verify.sh companion    # one suite
```

| Suite | Checks |
|---|---|
| `identity` | The triple and the bundle id are unique across every sibling checkout, and the documents name this plug-in's own |
| `companion` | The layer where a mistake would be **ours**: a channel off by one, a recall that forgets its mutes, a status field invented rather than reported, a judgement lost when the same seed arrives again with a fuller dump |
| `kernel` | The foundation's own check, including the SysEx harness — the half that can be wrong with no musical symptom |
| `gaps` | This plug-in has a section in the shared register, or the run fails |

Two divergences were planted to prove the suite bites, and both are bugs that
would destroy real work: a merge that overwrote a seed's marks, and a recall
that forgot its mutes.

## Building

```bash
git clone https://github.com/Enkerli/enkerli-swift ../enkerli-swift
```

Then open `SwiftRndCompanion.xcodeproj` (Xcode 27+, iOS/macOS 26.0+).

## What this plug-in is, in files

| File | Lines | What it is |
|---|---:|---|
| `Companion/Seed.swift` | ~140 | A seed you kept, and what the device said while it played |
| `Companion/CompanionState.swift` | ~230 | The library, the device status, and what to send next |
| `UI/SwiftRndCompanionMainView.swift` | ~320 | One screen |
| `AudioUnit/` (3 files) | ~130 | Two calls into `Shell`, and no parameters |

**The protocol is not in this repo.** `RND` and `RndCommand` are `Carrier`'s,
ported from `rnd-companion`'s plain C++17 and checked against frames captured off
real hardware. The SysEx path is the shared kernel's.

## What has not been done

- **The measurement.** See the top of this file.
- **No direct MIDI port.** Host-routed only, which is proven in AUM and does not
  work through Logic's or Bitwig's sanctioned paths.
- **The library is `UserDefaults` JSON**, not the suite's
  `enkerli-library-item` envelope, so it does not open anywhere else — and there
  is no export.
- **The tonic pulse is one render block long.** The JUCE version delayed its
  note-off by 100 ms. Whether the device needs that is untested, and the burst
  does not currently express a delay.
- **No AU parameters,** deliberately. Every control here is a message to
  hardware, and two of them put the device into a state this plug-in cannot
  undo. An automation lane that could set those would be a project that locks
  somebody's synth at bar 17.

## The full register

The shared gaps and the strategy for which get built back live in
[GAPS.md](https://github.com/Enkerli/enkerli-swift/blob/main/GAPS.md).

## Licence

Public domain, all the way down. See [LICENSE](LICENSE).
