// Curated top-level sections. Raw AppStream/descriptor categories map into this
// fixed set so the catalog filter stays small no matter how many raw categories
// appear. The keys are also the only values catalog.category may take: the
// descriptor audit rejects anything else, since an unmapped value would land
// the app in Utilities without anyone noticing.
// Values are stable slugs, not display text: the section is baked into the JSON
// at build time but rendered in the reader's language, so it has to survive as
// an identifier the site can look up (`section.<slug>`) rather than a string
// that is already English. The client-side category filter matches on this slug
// too, which keeps filtering locale-independent.
export const SECTION_MAP = {
  // AppStream has no category for this one, so `AI` is a FlatPark-only value an
  // app sets in its descriptor's catalog.category. It stays out of the metainfo,
  // where the app keeps a real AppStream category (Development, Office, …) so
  // desktop menus still place it sensibly.
  AI: 'ai',
  Development: 'development', IDE: 'development', Building: 'development',
  Finance: 'finance',
  // The fdo Network main category is too wide a section: chat, a browser and an
  // SSH client have nothing in common but the network. Here it keeps the web
  // and moving files (browsers, downloaders, cloud sync, file transfer, proxies,
  // feeds); talking to people is Communication, remote shells are System.
  Network: 'internet', News: 'internet', FileTransfer: 'internet', P2P: 'internet',
  // Messengers, team chat, video meetings and mail. fdo has no main category
  // for it, so `Communication` is a FlatPark-only value, like `AI`; the
  // metainfo keeps Network or Office.
  Communication: 'communication', Chat: 'communication', InstantMessaging: 'communication',
  Email: 'communication',
  RemoteAccess: 'system',
  Science: 'science', Education: 'science', Geoscience: 'science',
  // Flathub labels this section "Productivity", which is not a category of its
  // own: a descriptor says Office.
  Office: 'office', Spreadsheet: 'office',
  Graphics: 'graphics', Photography: 'graphics',
  AudioVideo: 'audio-video', Audio: 'audio-video', Video: 'audio-video', Player: 'audio-video',
  Game: 'games',
  System: 'system', Settings: 'system',
  // Protecting your own accounts, keys, files and money. Tools for testing or
  // investigating other systems file under Development (security-testing).
  Security: 'security',
  Utility: 'utilities',
};
export const sectionFor = (cat) => SECTION_MAP[cat] || 'utilities';

// Subcategories: the finer filters inside a section, and the only values
// catalog.subcategories may take (the audit rejects anything else). Each slug
// belongs to one section; an app that lists a subcategory of another section
// is listed in that section too (docs/packagers/categories.md). Labels are
// `subsection.<slug>` in the site's locale files.
export const SUBSECTIONS = {
  // ai
  'ai-chat': 'ai',
  'coding-agents': 'ai',
  'agents': 'ai',
  'local-models': 'ai',
  'image-generation': 'ai',
  'speech': 'ai',
  'ai-utilities': 'ai',
  // development
  'editors-ides': 'development',
  'databases': 'development',
  'api-clients': 'development',
  'git-devops': 'development',
  'reverse-engineering': 'development',
  'security-testing': 'development',
  // internet
  'browsers': 'internet',
  'downloads': 'internet',
  'cloud-storage': 'internet',
  'file-sharing': 'internet',
  'proxy-vpn': 'internet',
  'feeds': 'internet',
  // communication
  'chat': 'communication',
  'team-chat': 'communication',
  'meetings': 'communication',
  'email': 'communication',
  // office
  'documents': 'office',
  'pdf': 'office',
  'notes': 'office',
  'markdown': 'office',
  'tasks': 'office',
  'reading': 'office',
  'translation': 'office',
  // graphics
  'image-editing': 'graphics',
  'photography': 'graphics',
  'vector-design': 'graphics',
  'cad-bim': 'graphics',
  '3d': 'graphics',
  'fabrication': 'graphics',
  'image-tools': 'graphics',
  // audio-video
  'music': 'audio-video',
  'video': 'audio-video',
  'video-editing': 'audio-video',
  'audio-production': 'audio-video',
  'media-conversion': 'audio-video',
  // finance
  'trading': 'finance',
  'crypto': 'finance',
  'accounting': 'finance',
  // science
  'electronics': 'science',
  'simulation': 'science',
  'gis': 'science',
  // games
  'game-launchers': 'games',
  'game-tools': 'games',
  // system
  'terminals': 'system',
  'remote-access': 'system',
  'software': 'system',
  'system-tools': 'system',
  'hardware': 'system',
  // security
  'passwords': 'security',
  'encryption': 'security',
  'wallets': 'security',
  // utilities
  'files': 'utilities',
  'phone': 'utilities',
};

/** Every section an app is listed in: its own first, then those its subcategories add. */
export function sectionsFor(cat, subcategories = []) {
  const own = sectionFor(cat);
  const out = [own];
  for (const sub of subcategories) {
    const sec = SUBSECTIONS[sub];
    if (sec && !out.includes(sec)) out.push(sec);
  }
  return out;
}

// freedesktop additional categories that point at a subcategory: when the
// app's .desktop Categories= has one of these keys, the app usually belongs in
// one of the listed subcategories, so the audit warns when it lists none of
// them. Only categories that say something definite are here: Player, Viewer
// or Engineering fit too many subcategories to suggest one. IDE lists the
// specialised ones too: a game engine or a PLC editor is not editors-ides,
// which is for general programming.
// docs/packagers/categories.md shows the same pairs, per subcategory.
export const DESKTOP_SUBSECTIONS = {
  ArtificialIntelligence: ['ai-chat', 'coding-agents', 'agents', 'local-models', 'image-generation', 'speech', 'ai-utilities'],
  IDE: ['editors-ides', 'coding-agents', 'databases', 'game-tools', 'electronics'],
  TextEditor: ['editors-ides', 'markdown', 'notes'],
  Database: ['databases'],
  RevisionControl: ['git-devops'],
  Debugger: ['reverse-engineering', 'editors-ides', 'security-testing'],
  WebBrowser: ['browsers'],
  InstantMessaging: ['chat', 'team-chat'],
  Chat: ['chat', 'team-chat', 'ai-chat'],
  IRCClient: ['chat'],
  VideoConference: ['meetings', 'team-chat'],
  Email: ['email'],
  Feed: ['feeds'],
  News: ['feeds'],
  FileTransfer: ['downloads', 'cloud-storage', 'file-sharing', 'remote-access', 'phone'],
  P2P: ['downloads', 'file-sharing', 'proxy-vpn'],
  RemoteAccess: ['remote-access', 'phone'],
  WordProcessor: ['documents', 'markdown', 'notes'],
  Spreadsheet: ['documents'],
  Presentation: ['documents'],
  ProjectManagement: ['tasks'],
  Calendar: ['tasks', 'email'],
  Dictionary: ['translation'],
  RasterGraphics: ['image-editing', 'photography', 'image-tools'],
  Photography: ['photography', 'image-editing', 'image-tools'],
  VectorGraphics: ['vector-design', 'cad-bim', 'fabrication', 'image-tools', 'pdf'],
  Publishing: ['vector-design', 'documents'],
  '3DGraphics': ['3d', 'cad-bim', 'fabrication', 'image-generation'],
  AudioVideoEditing: ['video-editing', 'audio-production', 'media-conversion'],
  Midi: ['audio-production'],
  Mixer: ['audio-production'],
  Sequencer: ['audio-production'],
  Music: ['music', 'audio-production'],
  TV: ['video'],
  Recorder: ['video-editing', 'audio-production'],
  Electronics: ['electronics'],
  Geography: ['gis'],
  Maps: ['gis'],
  Geoscience: ['gis'],
  LauncherStore: ['game-launchers'],
  GameTool: ['game-tools'],
  TerminalEmulator: ['terminals'],
  PackageManager: ['software'],
  Monitor: ['system-tools'],
  HardwareSettings: ['hardware'],
  FileManager: ['files'],
  Archiving: ['files'],
  Compression: ['files'],
  Telephony: ['phone', 'meetings', 'chat'],
};
