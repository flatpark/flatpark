---
description: Where an app is listed on the site, with one category for its section and subcategories for the finer filters, some of which list it in a second section.
order: 2.5
---

# Categories

The site's app list has two levels. The sidebar lists sections, and a section
opens its subcategories to narrow the list: Development › Database clients,
AI › Coding agents. A package picks both in its `flatpark.yml`:

```yaml
catalog:
  category: AI                          # exactly one: the app's own section
  subcategories: [coding-agents, editors-ides]
```

- **`category`** is the section the app belongs to. Its card shows that
  section's name, and the home page counts it there. Each section is a
  freedesktop main category, `Finance`, `Security`, or one of FlatPark's own:
  `AI` and `Communication`. The audit
  rejects any other value. The values are listed in
  [the descriptor format](basics.md#flatparkyml).
- **`subcategories`** are zero or more slugs from the tables below. The audit
  rejects any slug that is not in them. Each subcategory belongs to one section.
- **A subcategory from another section lists the app there too.** In the
  example, `editors-ides` belongs to Development, so Cursor shows up under
  AI › Coding agents and under Development › Editors & IDEs. Its card still says
  AI. The tables mark the examples listed this way with ↗. Use this for an app
  that people really look for in two places: a coding agent that is also an IDE,
  or a dictation app that runs a local speech model. Don't use it to put an app
  in more places.

`catalog.tags` is a separate field and stays as it is: tags are free search
terms, and subcategories are a fixed list for the filters.

## Choosing

1. Pick the `category` for what the app is for, not how it is built. An SSH
   client is System, and Electron or "it has AI" doesn't make an app AI. An app is AI when running or driving a model
   *is* the app: a chat client, a coding agent, a model runner.
2. Add every subcategory that fits. Usually that is one or two. Start from
   the app's `.desktop` `Categories=`: the tables' last column gives the
   freedesktop categories that point at each subcategory, and the audit warns
   when the `.desktop` names one of them but the descriptor lists none of the
   subcategories it points at. Editors are filed by what they edit:
   `editors-ides` is for general programming, while a game engine is Games ›
   `game-tools`, a PLC editor Science › `electronics` and a Markdown editor
   Office › `markdown`.
3. If every subcategory you picked belongs to another section, check the
   `category` again: it probably belongs there. Keep it only when its section
   is the better first place to look for it. One example is Dangerzone,
   which is Office, for opening documents, but lists under Security ›
   Encryption, signing & privacy.
4. If nothing fits, leave `subcategories` out. The app still shows under its
   section's **All**. Don't pick a subcategory that only sort of fits.
5. A new subcategory needs about three apps that fit it, and the PR that adds
   it files them all. Add it to `SUBSECTIONS` in
   `scripts/lib/catalog-sections.mjs`, and to `DESKTOP_SUBSECTIONS` there when
   a freedesktop category points at it; add its label (`subsection.<slug>`)
   to the site's locale files, and a row to this page.

## Subcategories

The last column is the `.desktop` `Categories=` values that point at the
subcategory (`DESKTOP_SUBSECTIONS`). `ArtificialIntelligence` points at the
whole AI section.

### AI

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `ai-chat` | Chat clients and assistants for cloud or local models. | Claude, ChatGPT, Kelivo, AnythingLLM | `Chat` |
| `coding-agents` | Agentic code editors, agent workspaces, control planes for agents. | Cursor, Kiro, Cline, T3 Code, Delta ↗ | `IDE` |
| `agents` | Desktop agents for files, the browser or office work, not code. | WorkBuddy CN, Grok Bot, thClaws, BrowserOS neo ↗ | — |
| `local-models` | Runners and servers for local LLMs, and training tools. | Ollama, llama.cpp, KoboldCpp, Unsloth Studio | — |
| `image-generation` | Front ends for image and video generation. | Comfy Desktop, Invoke Community Edition, ArtCraft Studio, Scumble ↗ | `3DGraphics` |
| `speech` | Speech recognition and synthesis, dictation, transcription. | audio.cpp, speech.cpp, Vibe, OpenWhispr, Music Generator ↗ | — |
| `ai-utilities` | Switching accounts or configs, routing models, tracking usage. | CC Switch, Cockpit Tools, magpie, TokenFlow | — |

### Development

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `editors-ides` | Code editors and IDEs for general programming. A game engine, a PLC editor or a CAD tool goes in its own field. | Visual Studio Code, PyCharm Community, Positron, Cursor ↗ | `IDE`, `TextEditor`, `Debugger` |
| `databases` | SQL, NoSQL and search engine clients. | HeidiSQL, DBX, Tabularis, Elasticvue | `IDE`, `Database` |
| `api-clients` | HTTP, GraphQL, gRPC and MQTT clients for testing APIs. | Yaak, Altair GraphQL Client, Pororoca | — |
| `git-devops` | Git clients, forge notifications, CI runners, Kubernetes, container dev environments. | GitKraft, Gitify, Aptakube | `RevisionControl` |
| `reverse-engineering` | Disassemblers, decompilers, binary viewers. | ILSpy, XPEViewer, Godot RE Tools | `Debugger` |
| `security-testing` | Pentesting, CTF toolkits, forensics, incident response: tools for testing or investigating systems. | Yakit, AntSword, Autopsy, Muteki ↗ | `Debugger` |

### Communication

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `chat` | Messengers, chat communities, Fediverse clients. | AyuGram, Beeper, Weixin, Whalebird | `InstantMessaging`, `Chat`, `IRCClient`, `Telephony` |
| `team-chat` | Workplace messengers and team chat. | Lark, WPS协作, WeCom, Cumora ↗ | `InstantMessaging`, `Chat`, `VideoConference` |
| `meetings` | Video meetings and conferencing. | WeMeet, Lark, Rusty Teams | `VideoConference`, `Telephony` |
| `email` | Mail clients, with or without calendar and contacts. | Hylki, Flectar Mail, MailCraft | `Email`, `Calendar` |

### Web & Transfers

Browsers, downloads and moving files. Talking to people is Communication; SSH and remote desktops are System.

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `browsers` | Web browsers. | Google Chrome, Brave Origin, Ladybird | `WebBrowser` |
| `downloads` | Download managers, media downloaders, P2P sharing. | Xtreme Download Manager, gallery-dl, yt-dlp ↗ | `FileTransfer`, `P2P` |
| `cloud-storage` | Cloud drive and sync clients, multi-protocol file clients. | MEGAsync, Insync, Nutstore | `FileTransfer` |
| `file-sharing` | Sending files between devices, FTP and SFTP transfer. | croc, AlterSend, AeroFTP | `FileTransfer`, `P2P` |
| `proxy-vpn` | Front ends for proxy cores, VPN and overlay networks. | FlClash, v2rayN, Drosophila | `P2P` |
| `feeds` | RSS and Atom readers. | Folo, Fluent Reader, mdSilo ↗ | `Feed`, `News` |

### Office

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `documents` | Office suites, word processors, spreadsheets, presentations. | WPS Office Intl, FreeOffice, Euro-Office | `WordProcessor`, `Spreadsheet`, `Presentation`, `Publishing` |
| `pdf` | PDF viewers and editors; merging, splitting and converting PDFs. | Stirling PDF, PDFsam Basic, PDF.js | `VectorGraphics` |
| `notes` | Note apps, notebooks, outliners, knowledge bases. | AFFiNE, UpNote, NoteGen, Tine | `TextEditor`, `WordProcessor` |
| `markdown` | Editors for Markdown files on disk, for prose rather than code. | Markra, MarkVerse, MarkFlowy, Imladris ↗ | `TextEditor`, `WordProcessor` |
| `tasks` | To-do lists, planners, Kanban, Gantt charts, Pomodoro timers. | Tasks.org, ProjectLibre, Kanri | `ProjectManagement`, `Calendar` |
| `reading` | E-book, comic and manga readers and libraries. | calibre, Thorium Reader | — |
| `translation` | Translators and dictionaries. | Eudic, NextAI Translator | `Dictionary` |

### Graphics & Design

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `image-editing` | Raster editors, painting, pixel art, image processing from the command line. | ImageMagick, LibreSprite, Photon Studio | `RasterGraphics`, `Photography` |
| `photography` | RAW developers, photo libraries, importing from cameras and phones. | darktable, Lap, ChimpStackr | `RasterGraphics`, `Photography` |
| `vector-design` | Vector illustration, UI design, desktop publishing, whiteboards. | OpenPencil, tldraw office, Open Publisher | `VectorGraphics`, `Publishing` |
| `cad-bim` | 2D and 3D CAD, BIM, viewers for building models. | IngeCAD, SolidCraft, Open BIM Suite | `VectorGraphics`, `3DGraphics` |
| `3d` | Sculpting, modelling, texturing, materials. | SculptForge, TextureCraft | `3DGraphics` |
| `fabrication` | Laser, CNC and 3D printer slicers and CAM, cutting, embroidery. | CrealityPrint, KizamuBeam, StitchFoundry | `VectorGraphics`, `3DGraphics` |
| `image-tools` | Image viewers, screenshots, compression, metadata, uploading images. | ImageGlass, XerahS, eSearch | `RasterGraphics`, `Photography`, `VectorGraphics` |

### Audio & Video

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `music` | Music players and streaming clients, internet radio. | foobar2000, DeaDBeeF, Spotifast | `Music` |
| `video` | Video players, IPTV and streaming clients, media centres. | VLC Nightly, IPTVnator, PiliPlus | `TV` |
| `video-editing` | Video editors, motion graphics, subtitles, screen recording. | DaVinci Resolve, OpenShot Video Editor, Subtitle Edit | `AudioVideoEditing`, `Recorder` |
| `audio-production` | DAWs, audio editors, DJ software, trackers, metering and analysis. | Audacity, SunVox, Sonic Visualiser | `AudioVideoEditing`, `Midi`, `Mixer`, `Sequencer`, `Music`, `Recorder` |
| `media-conversion` | Transcoders, disc rippers, upscalers, video downloaders. | FFmpeg, Shutter Encoder, Video2X | `AudioVideoEditing` |

### Finance

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `trading` | Quotes, charting, brokers' trading platforms, backtesting. | TradingView, TDX, IBKR Desktop | — |
| `crypto` | Cryptocurrency wallets, exchanges, portfolio trackers. | Cake Wallet, RetoSwap, rotki | — |
| `accounting` | Budgets, net worth, tax, bookkeeping, point of sale. | Wealthfolio, Bipe, rotki | — |

### Science

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `electronics` | Circuit simulators, schematic and PCB editors, PLC programming. | LTspice, QSPICE, PCBCraft, KatieCAD ↗ | `IDE`, `Electronics` |
| `simulation` | FEM, physics, energy and system simulation. | Gmsh, MuJoCo, EnergyPlus, OpenModelica | — |
| `gis` | GIS, maps, drone imagery, flight logs. | GeoLibre, RustGIS, Open DroneLog | `Geography`, `Maps`, `Geoscience` |

### Games

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `game-launchers` | Game stores, launchers, mod managers, wrappers that run one game. | Hydra Launcher, Game Jolt, BedrockOnLinux | `LauncherStore` |
| `game-tools` | Game engines and their editors, save editors, modding and asset tools. | Redot Engine, PKHeX-Avalonia, Godot RE Tools ↗ | `IDE`, `GameTool` |

### System

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `terminals` | Terminal emulators, including SSH clients built around a terminal. | Ghostty, Tabby, Netcatty | `TerminalEmulator` |
| `remote-access` | SSH clients, remote shells, remote desktop viewers. | Netcatty, electerm, UU Remote Viewer, Navop ↗ | `FileTransfer`, `RemoteAccess` |
| `software` | App stores, package and AppImage managers, Wine prefix managers, sandbox permission editors. | Parkland, Software Next, Cellar | `PackageManager` |
| `system-tools` | System monitors, cleaners, hardening, power and autostart, boot media, virtual machines. | bottom, Ventoy, virt-meow | `Monitor` |
| `hardware` | Configuring keyboards, mice and other peripherals. | OpenLogi, Vial, immurok ↗ | `HardwareSettings` |

### Security

Tools for protecting your own accounts, keys, files and money. Tools for testing or investigating other systems are Development › `security-testing`.

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `passwords` | Password managers, 2FA, hardware security keys. | Enpass, NordPass, Authme, Bramble | — |
| `encryption` | Encryption and OpenPGP keys, smart card and certificate signing, hiding data, stripping metadata, sanitizing untrusted files. | Tessera, rPGP, Assinador Serpro, Dangerzone ↗ | — |
| `wallets` | Cryptocurrency wallets, which also stay in Finance › `crypto`. | Cake Wallet ↗, Electrum-LTC ↗ | — |

### Utilities

| Subcategory | For | For example | Desktop category |
|---|---|---|---|
| `files` | File managers, syncing folders, archives, file converters. | 7-Zip, Sigma File Manager, Filee | `FileManager`, `Archiving`, `Compression` |
| `phone` | Phone mirroring and pairing, calls and messages, sideloading, adb. | scrcpy, QtScrcpy, Valent, Rollcopy ↗ | `FileTransfer`, `RemoteAccess`, `Telephony` |
