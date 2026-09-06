# Working on SwiftRndCompanion

*Short on purpose. This plug-in talks to somebody else's hardware over a
protocol nobody published, so most of these rules are about not claiming things.*

---

## The three things that surprise everybody

**Nothing builds without the foundation checked out beside this repo.**

```bash
git clone https://github.com/Enkerli/enkerli-swift ../enkerli-swift
```

Override with `ENKERLI_SWIFT=...`. Without it every suite fails, deliberately.

**This has never been run against an RND.** `Scripts/verify.sh companion`
checks bytes and bookkeeping. Whether the device does what those bytes ask is
not knowable from a test, a host, or anything except hardware on a desk. Say
that when reporting a green — it is not a caveat, it is the state of the work.

**The protocol is observed, not published.** It comes from the Seed Lab web
app's client code and a capture off real hardware. `rnd-companion/docs/PROTOCOL.md`
records what is confirmed and what is inferred, and a firmware update can
invalidate any of it.

```bash
Scripts/verify.sh              # all suites
Scripts/verify.sh companion    # one
```

---

## Rules that are not negotiable

**The component triple is forever.** `aumi/RnCo/Enke` — not `Rndc`, which is the
JUCE RND Companion's and would collide with the AUv3 that build ships. So is the
bundle identifier, `com.enkerli.SwiftRndCompanion`. `verify.sh identity` checks
both, and checks that this file and the README name the same code the plist
does.

**Never show a value the device did not report.** Every field of
`RndDeviceStatus` is optional and none is inferred. An unsolicited seed
broadcast says the seed and nothing else; a stale tempo beside a fresh seed is a
lie about a machine somebody is listening to. If you find yourself adding a
default, you are inventing a fact about hardware.

**Never poll.** `unlockAndDump` is the only known way to ask, and it costs an
audible mute. It is a button and never a timer. Following is free, because the
device broadcasts its seed whenever it changes.

**A seed's metadata cannot be recovered.** We do not reimplement the generator,
so tempo, tonic, scale and engine names exist only because somebody was
listening. `SeedLibrary.keep` therefore *merges* — a fuller report fills in what
it knows and a sparser one erases nothing — and it never touches the marks. A
seed heard again must not lose what you said about it. Both halves are checked,
and the planted divergence that overwrote the marks fails two cases.

**Passes, not ratings.** The JUCE build's unrated / keep / pass is the collapse
`TakeDisposition` exists to refuse. Do not add a rating, a score, or an average.

**The mutes are part of the judgement.** "I liked this" and "I liked *this part*
of this" are different, and which voices were silenced is which one was meant.
Recall restores them, addressing all four voices so a recall does not depend on
what came before.

**Two controls lock the device.** Scale and tonic cannot be cleared by anything
known except a power cycle. The interface warns before they are touched. Do not
make either host-automatable, and do not add automation for the ones that would
be safe — two automatable controls beside six that cannot be would read as an
oversight rather than as a decision.

**Run the kernel suite after touching the SysEx path.** A wrongly framed packet
has no musical symptom at all.

---

## Where a change belongs

| It is | Put it |
|---|---|
| The RND wire protocol or its commands | `enkerli-swift` → `Sources/Carrier` (`RndProtocol.swift`) |
| Anything about judging material | `Sources/Carrier` — it is already there |
| A render-thread capability | `Sources/Kernel` **and** its harness |
| A control any plug-in could use | `Sources/UI` |
| About *this device as a product* | here |

---

## House style

The prose in this repo explains *why*, records what was measured, and says
plainly what is not known — which here is most of it. When you are unsure
whether something works, write that down instead of rounding up. The README's
"Read this before anything else" section is the model, and it is at the top
rather than the bottom on purpose.
