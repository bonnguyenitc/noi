# Noi

**English** · [Tiếng Việt](README.vi.md)

Push-to-talk dictation for macOS. Hold a key, speak, let go: your words appear at the cursor, in any app. Speech is recognized on your Mac, never in the cloud.

![The four listening effects: Bars, Siri Wave, Glowing Edge and Orb](docs/effects.png)

## Features

- **Works anywhere you can type.** Hold <kbd>⌥</kbd> <kbd>Space</kbd> to speak, release to insert, press <kbd>Esc</kbd> to cancel. The shortcut can be changed.
- **Live text.** Words show up in a floating capsule while you speak.
- **On-device recognition.** Vietnamese is built in. Dozens of other languages can be downloaded, 30–38 MB per model.
- **Optional translation.** Speak one language and insert another, using macOS's own on-device translation.
- **Your look.** Four listening effects, with preset colors or one of your own. Reduce Motion is respected.
- **Interface** in English, Vietnamese and Simplified Chinese.

## Requirements

- A Mac with Apple silicon
- macOS 26 or later
- Xcode 26 or later, to build it

## Install

There is no prebuilt download yet. Build the app from the project folder:

```sh
xcodebuild -project Noi.xcodeproj -scheme Noi -configuration Release \
  -derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
ditto build/Build/Products/Release/Noi.app /Applications/Noi.app
open /Applications/Noi.app
```

This signs the app for your Mac only. macOS may ask for the permissions again after each rebuild; to avoid that, sign with your own certificate and team instead.

## Permissions

| Permission | Why |
| --- | --- |
| Microphone | To hear you while the shortcut is held |
| Accessibility | To paste the text into the app you are using |

Without Accessibility, Noi copies the text so you can paste it yourself.

## Usage

Noi lives in the menu bar. Open **Settings…** from its menu, or open the app again if the icon is hidden.

- **General**: microphone, spoken language, translation, shortcut, permissions, app language and opening at login.
- **While Listening**: effect and color, with a live preview.

### Good to know

- Noi inserts text by pasting it, then puts your clipboard back.
- It does not type into password fields.
- You choose the spoken language; Noi does not detect it.
- Pasting uses the key at the US position of <kbd>V</kbd>, so it may fail on layouts such as Dvorak.

## Privacy

Audio is processed in memory on your Mac. Noi does not save or upload it, and it has no analytics or accounts. The network is used only when you choose to download:

- a language model, from the [tinyasr repository](https://github.com/dkaraush/tinyasr) on GitHub;
- a translation pack, which macOS gets from Apple.

## Development

Open `Noi.xcodeproj` in Xcode. There are no packages to install: the recognizer is a static library in `Vendor/`.

| File | Role |
| --- | --- |
| `Noi/AppModel.swift` | App state and the dictation flow |
| `Noi/Mic.swift` | Microphone capture, 16 kHz mono |
| `Noi/Recognizer.swift` | Streaming recognition through tinyasr |
| `Noi/Languages.swift` | Languages and model downloads |
| `Noi/Translator.swift` | macOS translation |
| `Noi/Inserter.swift` | Pasting into the front app |
| `Noi/HUD.swift` | The floating capsule |
| `Noi/ListeningEffect.swift` | Effects, colors and their settings |
| `Noi/Localizable.xcstrings` | Interface text; Vietnamese is the source language |

Debug builds can play a 16 kHz mono file in place of the microphone. Quit any running Noi first, then hold the shortcut as usual:

```sh
xcodebuild -project Noi.xcodeproj -scheme Noi -configuration Debug \
  -derivedDataPath build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
NOI_FEED=/path/to/speech.wav build/Build/Products/Debug/Noi.app/Contents/MacOS/Noi
```

## Contributing

Issues and pull requests are welcome. For a bug, include your macOS version, Mac model, spoken language and the app you were dictating into. For a change, keep it focused, describe how you tested it, and add English and Simplified Chinese translations for any new text.

## Acknowledgements

- [tinyasr](https://github.com/dkaraush/tinyasr): speech recognition library and models (Apache-2.0)
- [Silero VAD](https://github.com/snakers4/silero-vad): voice activity detection (MIT)
- [siriwave](https://github.com/kopiro/siriwave): basis of the Siri Wave effect (MIT)
- [IntelligenceGlow](https://github.com/Livsy90/IntelligenceGlow): basis of the Glowing Edge effect (MIT)

Their full licenses are in [ThirdPartyNotices.txt](Noi/ThirdPartyNotices.txt). Siri and Apple Intelligence are trademarks of Apple Inc.; Noi is not affiliated with Apple.

## License

[MIT](LICENSE). Third-party components keep their own licenses.
