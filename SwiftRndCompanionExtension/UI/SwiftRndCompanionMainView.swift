//
//  SwiftRndCompanionMainView.swift
//  SwiftRndCompanionExtension
//
//  One screen: what the device is playing, what to do to it, and what you kept.
//
//  Two things this interface refuses to do, and both are the point:
//
//  · **It never shows a value the device did not report.** Every status field is
//    optional and an absent one reads as absent. An unsolicited seed broadcast
//    says the seed and nothing else, and a stale tempo beside a fresh seed would
//    be a lie about a machine somebody is listening to.
//  · **It never polls.** Asking costs an audible mute, so asking is a button.
//    Following is free, because the device broadcasts its seed whenever it
//    changes — so following is the normal mode and asking is the exception.
//
//  The controls that **lock on the hardware** — scale and tonic — say so on
//  screen. Nothing in the observed vocabulary clears that lock; only a power
//  cycle is known to. A control whose effect cannot be undone should say so
//  before it is touched, not in a document.
//

import SwiftUI
import Carrier
import Shell
import UI
import Combine

struct SwiftRndCompanionMainView: View {
    var parameterTree: ObservableAUParameterGroup
    weak var audioUnit: SwiftRndCompanionAudioUnit?

    @State private var state = CompanionState()
    @Environment(\.colorScheme) private var colorScheme

    /// Five a second. Following the device is the normal mode and the render
    /// thread never calls anybody, so somebody has to look.
    private let tick = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    /// The chosen theme, or the host's when nothing has been chosen.
    ///
    /// An AUv3 lives inside somebody else's window, and a host can present dark
    /// chrome while handing the extension a light environment — or change its
    /// mind when the plug-in moves between a rack and a full-screen view.
    private var theme: MelGenTheme { themePreference.theme(in: colorScheme) }

    @AppStorage("SwiftRndCompanion.theme") private var themeRaw = ThemePreference.system.rawValue
    private var themePreference: ThemePreference {
        ThemePreference(rawValue: themeRaw) ?? .system
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MelGenMetrics.space3) {
                settingsRow
                device
                tracks
                sending
                shaping
                library
            }
            .padding(MelGenMetrics.space3)
        }
        .background(theme.background)
        .onAppear { state = audioUnit?.listen() ?? state }
        .onReceive(tick) { _ in if let audioUnit { state = audioUnit.listen() } }
    }

    // MARK: - What it is playing

    private var device: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Eyebrow(text: "RND", theme: theme)
                Spacer(minLength: 0)
                Button("Ask") {
                    state = audioUnit?.perform { _ in RndCommand.unlockAndDump() } ?? state
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(minHeight: MelGenMetrics.controlHeight)
                .accessibilityHint("Clears the play lock and asks for a status dump. "
                                   + "Briefly audible as a mute.")
            }

            Text(state.status.seed.map(RND.formatSeed) ?? "no seed heard yet")
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .foregroundStyle(state.status.seed == nil ? theme.textMuted : theme.text)

            Text(reported)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)

            if state.framesDamaged > 0 {
                Label("\(state.framesDamaged) frame(s) arrived carrying our tag and "
                      + "did not survive — this host is damaging SysEx",
                      systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.warning)
            } else if state.framesUnderstood == 0 {
                Text("Nothing has arrived. If a device is attached and this stays "
                     + "empty, the host may not be carrying SysEx in — which is "
                     + "what SwiftRndSysExProbe is for.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    /// Only what was actually reported. Absent fields are absent.
    private var reported: String {
        var parts: [String] = []
        if let tonic = state.status.tonic, let scale = state.status.scaleIndex {
            parts.append("\(RND.tonicName(Int(tonic))) \(RND.scaleName(Int(scale)))")
        }
        if let tempo = state.status.tempoBPM { parts.append("\(tempo) BPM as reported") }
        if !state.status.engines.isEmpty {
            parts.append(state.status.engines.map(\.name).joined(separator: ", "))
        }
        return parts.isEmpty ? "nothing else reported" : parts.joined(separator: " · ")
    }

    // MARK: - The four voices

    /// Muting is CC7 = 0 on a track's own channel; there is no mute message
    /// because the device does not need one, and no solo because muting the rest
    /// is what solo is.
    private var tracks: some View {
        VStack(alignment: .leading, spacing: MelGenMetrics.space2) {
            HStack {
                Eyebrow(text: "Voices", theme: theme)
                Spacer(minLength: 0)
                Button("All on") {
                    state = audioUnit?.perform { $0.unmuteAll() } ?? state
                }
                .font(.system(size: 11))
                .foregroundStyle(theme.accent)
                .frame(minHeight: MelGenMetrics.controlHeight)
            }
            HStack(spacing: MelGenMetrics.space2) {
                ForEach(0..<RND.maxTracks, id: \.self) { track in
                    let muted = state.mutedTracks.contains(track)
                    let name = state.status.engines.first { $0.index == UInt8(track) }?.name
                    Button {
                        state = audioUnit?.perform { $0.setMute(track, !muted) } ?? state
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(track + 1)")
                                .font(.system(size: 13, weight: .semibold))
                            Text(name ?? "—")
                                .font(.system(size: 9))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: MelGenMetrics.controlHeight)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(muted ? theme.textMuted : theme.text)
                    .background(RoundedRectangle(cornerRadius: MelGenMetrics.radiusSmall)
                        .fill(muted ? theme.sunken : theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: MelGenMetrics.radiusSmall)
                        .stroke(muted ? theme.border : theme.borderStrong))
                    .accessibilityLabel("Voice \(track + 1)\(name.map { ", \($0)" } ?? "")")
                    .accessibilityValue(muted ? "muted" : "sounding")
                    .simultaneousGesture(LongPressGesture().onEnded { _ in
                        state = audioUnit?.perform { $0.solo(track) } ?? state
                    })
                }
            }
            Text("Tap to mute. Hold to solo — which is muting the rest, because "
                 + "that is all solo is here.")
                .font(.system(size: 10))
                .foregroundStyle(theme.textMuted)
        }
    }

    // MARK: - Sending one

    private var sending: some View {
        VStack(alignment: .leading, spacing: MelGenMetrics.space2) {
            Eyebrow(text: "Send a seed", theme: theme)
            HStack(spacing: MelGenMetrics.space2) {
                TextField("0x00000000", text: Binding(
                    get: { state.seedText },
                    set: { text in state = audioUnit?.update { $0.seedText = text } ?? state }))
                    .font(.system(size: 13, design: .monospaced))
                    .textFieldStyle(.plain)
                    .frame(minHeight: MelGenMetrics.controlHeight)
                    .padding(.horizontal, MelGenMetrics.space2)
                    .background(RoundedRectangle(cornerRadius: MelGenMetrics.radiusSmall)
                        .fill(theme.sunken))

                Button("Send") {
                    guard let value = state.typedSeed else { return }
                    state = audioUnit?.perform { _ in RndCommand.seed(value) } ?? state
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(state.typedSeed == nil ? theme.textDisabled : theme.accent)
                .frame(minHeight: MelGenMetrics.controlHeight)
                .disabled(state.typedSeed == nil)

                Button("Keep") {
                    state = audioUnit?.update { _ = $0.keepCurrent() } ?? state
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(state.status.seed == nil ? theme.textDisabled : theme.accent)
                .frame(minHeight: MelGenMetrics.controlHeight)
                .disabled(state.status.seed == nil)
                .accessibilityHint("Keeps what the device is playing, with whatever "
                                   + "it has told us about it")
            }
        }
    }

    // MARK: - Scale and tonic

    private var shaping: some View {
        VStack(alignment: .leading, spacing: MelGenMetrics.space2) {
            Eyebrow(text: "Scale and tonic", theme: theme)
            Text("These lock on the device. Nothing known clears the lock except "
                 + "a power cycle — after setting one, the same seed produces "
                 + "different engines.")
                .font(.system(size: 10))
                .foregroundStyle(theme.warning)

            ChipPicker(options: (0..<RND.numTonics).map {
                           (value: $0, label: RND.tonicName($0))
                       },
                       selection: Binding(
                           get: { Int(state.status.tonic ?? 0) },
                           set: { pitchClass in
                               state = audioUnit?.perform { _ in
                                   RndCommand.tonic(pitchClass)
                               } ?? state
                           }),
                       theme: theme)

            ChipPicker(options: (0..<RND.numScales).map {
                           (value: $0, label: RND.scaleName($0))
                       },
                       selection: Binding(
                           get: { Int(state.status.scaleIndex ?? 0) },
                           set: { index in
                               state = audioUnit?.perform { _ in
                                   RndCommand.scale(index)
                               } ?? state
                           }),
                       theme: theme)
        }
    }

    // MARK: - What you kept

    private var library: some View {
        VStack(alignment: .leading, spacing: MelGenMetrics.space2) {
            HStack {
                Eyebrow(text: "Kept · pass \(state.pass)", theme: theme)
                Spacer(minLength: 0)
                if !state.seeds.isEmpty {
                    Button("Next pass") {
                        state = audioUnit?.update { $0.pass += 1 } ?? state
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(theme.accent)
                    .frame(minHeight: MelGenMetrics.controlHeight)
                }
            }

            if state.seeds.isEmpty {
                Text("Nothing kept yet. When the device plays something worth "
                     + "remembering, Keep stores the seed with whatever it "
                     + "reported at the time — that metadata cannot be "
                     + "recovered later, because we do not reimplement its "
                     + "generator.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textMuted)
            }

            ForEach(state.ordered) { seed in
                VStack(alignment: .leading, spacing: MelGenMetrics.space2) {
                    Button {
                        state = audioUnit?.perform { $0.recall(seed) } ?? state
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(seed.displayName)
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                Spacer(minLength: 0)
                                if let mark = seed.latestMark {
                                    Label(mark.disposition.chipLabel,
                                          systemImage: mark.disposition.symbolName)
                                        .font(.system(size: 10))
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                            Text(seed.summary)
                                .font(.system(size: 10))
                                .foregroundStyle(theme.textMuted)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: MelGenMetrics.controlHeight)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.text)
                    .accessibilityHint("Sends this seed to the device, with the "
                                       + "voices it was kept with")

                    if seed.id == state.currentSeedID {
                        DispositionBar(current: seed.mark(onPass: state.pass)?.disposition,
                                       theme: theme,
                                       onSelect: { disposition in
                                           guard let disposition else { return }
                                           state = audioUnit?.update {
                                               $0.judge(disposition, seed: seed)
                                           } ?? state
                                       })
                        TagField(tags: seed.tags,
                                 suggestions: state.tagVocabulary.suggestions,
                                 theme: theme,
                                 onCommit: { tags in
                                     state = audioUnit?.update {
                                         $0.retag(seed.tags + tags, seed: seed)
                                     } ?? state
                                 })
                    }
                }
                .padding(MelGenMetrics.space2)
                .background(RoundedRectangle(cornerRadius: MelGenMetrics.radiusSmall)
                    .fill(seed.id == state.currentSeedID ? theme.raised : theme.sunken))
            }
        }
    }

    // MARK: - Shared settings
    //
    // The theme chip and panic, from the package. Every plug-in in the suite
    // wanted the same ones, which is the whole argument for having a
    // foundation applied to interface rather than to theory.

    private var settingsRow: some View {
        HStack(spacing: MelGenMetrics.space2) {
            ThemeChip(preference: Binding(get: { themePreference },
                                          set: { themeRaw = $0.rawValue }),
                      theme: theme)
            Spacer(minLength: 0)
                Button("Panic") { audioUnit?.panic() }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.warning)
                    .frame(minHeight: MelGenMetrics.controlHeight)
                    .accessibilityHint("Ends every note this plug-in is holding")
        }
    }
}
