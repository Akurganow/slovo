---
description: How sound cues and Mute Audio While Dictating behave during a dictation.
paths:
  - "Sources/SlovoCore/Orchestrator.swift"
  - "Sources/SlovoCore/FSM/DictationFsm.swift"
  - "Sources/SlovoCore/Audio/DictationCueController.swift"
  - "Sources/SlovoCore/Audio/SystemAudioController.swift"
  - "Sources/SlovoCore/Audio/CoreAudioOutputMute.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Audio/PriorAudioState.swift"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Tests/SlovoCoreTests/*Cue*.swift"
globs:
  - "Sources/SlovoCore/Orchestrator.swift"
  - "Sources/SlovoCore/FSM/DictationFsm.swift"
  - "Sources/SlovoCore/Audio/DictationCueController.swift"
  - "Sources/SlovoCore/Audio/SystemAudioController.swift"
  - "Sources/SlovoCore/Audio/CoreAudioOutputMute.swift"
  - "Sources/SlovoCore/Audio/OutputMuteAvailability.swift"
  - "Sources/SlovoCore/Audio/PriorAudioState.swift"
  - "Sources/SlovoCore/Resources/AudioCues/**"
  - "Sources/slovo/AppDelegate+SoundCues.swift"
  - "Sources/slovo/AppDelegate+OutputMute.swift"
  - "Tests/SlovoCoreTests/*Cue*.swift"
---

# Sound cues

The sound cues switch in Settings → General, and beside Mute Audio While
Dictating in the menu-bar dropdown, is on by default.

- **Cues are fire-and-forget: no dictation step ever waits on audio.** A cue that
  plays late, fails, or never reports completion must never delay the microphone,
  the key-up, or the text pipeline — while still playing reliably itself.
- Once capture and recognition are ready, Start plays. Recognition receives
  every captured sample from the first callback, including speech before the cue.
  Nothing is withheld, blanked or cut for a cue.
- A cue the microphone hears can reach recognition. The accepted cost: in a quiet
  room, a press with no speech can insert a stray phrase. Turning
  Sound Cues off avoids it.
- Output is muted once Start is done; a hold that ended first drops that mute
  instead of silencing audio after the fact. A cue that never reports completion
  is released by a deadline, and the mute lands then — the deliberate trade for
  never stranding the pipeline.
- Until the mute lands, other speaker sound can reach recognition: until Start
  finishes, and until the deadline when the alert service is stuck. With
  Mute Audio While Dictating off no mute lands, so it can reach recognition for the
  whole hold.
- A failed mute or restore never stops or blocks the dictation. A failed mute
  plays Error at once, and the hold records on. A failed restore adds Error
  behind End, and none on a cancelled hold. On an output device where macOS can
  set neither the mute nor the volume, nothing can fail.
- **End marks the end of AUDIO RECORDING, not a successful transcription.** At
  key-up Slovo stops capture, restores output, and queues End right there, so the
  sound lands with the glyph change instead of trailing the transcript. It is
  queued after the restore, since End sent into muted output would not be heard,
  and never delays cleanup or translation.
- Any failure after the recording ended — silence, finalization, cleanup, or
  insertion — adds Error behind End through the same FIFO; a failure that cut the
  recording short produces Error alone. Intentional cancellation is silent, with
  neither End nor Error.
- The queue is per-dictation, so one dictation's remaining audio never delays the
  next one's cue and back-to-back cues may briefly overlap — deliberately, since
  delaying the microphone is the worse outcome.
- Cue loudness follows the macOS system alert volume — Slovo has no volume
  setting.
