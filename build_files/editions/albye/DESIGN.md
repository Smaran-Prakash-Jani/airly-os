# Albye Airly OS: the assistant

Albye Airly OS is the Airly desktop with a voice assistant built into the system (not an app you
add). Everything below runs on the computer by default; cloud models are opt-in.

## Wake word

- Default phrases: **"Hey Albye"** and **"Hey Airly"**. In Settings, the user can add their own:
  type a name and Albye answers to "Hey <name>". Each phrase can be switched off.
- Engine: open-vocabulary keyword spotting from [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)
  (Apache-2.0). Phrases are given as text, so a custom name needs no training and no download.
  Runs on the processor, a few percent of one core, microphone audio never leaves the computer.
- Settings: sensitivity slider, a "Say it now" test that shows when it heard the phrase, and a
  push-to-talk key (Meta+Space held) for people who don't want an always-on microphone.
- The assistant's display name follows the first wake phrase (a custom name renames it).

## The rest of the pipeline (planned)

1. Speech to text: whisper.cpp, built by us with Vulkan (AMD/Intel) or CUDA (NVIDIA edition).
2. Thinking: a local model through llama.cpp (small model on 8 GB machines, 7-8B with 8 GB of
   video memory), or Claude, ChatGPT or Gemini with an API key or a connected account.
3. Doing: tools that act on the desktop through D-Bus and KDE's own interfaces: open and switch
   apps, settings (Wi-Fi, Bluetooth, brightness, dark mode, Focus), files, media, reminders,
   messages, and running commands after the user confirms.
4. Speaking: Piper text to speech, several voices, offline.
5. Looks: a glass orb at the top of the screen while listening, with the live transcript.
