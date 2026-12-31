// Optional overrides that come with a shared component rather than with the
// package: every app that mounts org.flatpark.Mise can switch it off, and every
// app built with the shared SDK extension launcher can turn SDK extensions on.
// The catalog adds them to the app's own catalog.optional_overrides, in the same
// shape, with `source` naming the component; their IDs are reserved
// (catalog-details.mjs) so a package's entry cannot collide with them.
//
// The words live here, once, instead of in every package's metainfo.
import { MISE_ID } from './flatpark-mise.mjs';

// `input: 'sdk-extensions'`: the user names the extensions (comma-separated, or
// `*` for every installed one) and the consumer adds
// `--env=FLATPAK_ENABLE_SDK_EXT=<names>` after `args`. Only this entry uses it.
export const SDK_EXT_ENV = 'FLATPAK_ENABLE_SDK_EXT';
export const SDK_LAUNCHER = '_shared/sdk-extension-launcher.sh';
// Tools a package suggests (docs/packagers/toolchains.md#suggested-tools).
export const MISE_SUGGESTIONS = '/app/share/flatpark/mise/config.toml';

export function componentOverrides({ uses = [], sdkLauncher = false, miseSuggestions = false, runtimeVersion = '' } = {}) {
  const out = [];
  if (uses.some((use) => use.id === MISE_ID)) {
    out.push({
      id: 'mise-off',
      source: 'mise',
      title: { en: 'Switch off the bundled mise', 'zh-Hans': '关闭内置 mise' },
      detail: {
        en: 'The app comes with mise: tools you add with it stay in the app\'s own data folder and run inside the sandbox. ' +
          (miseSuggestions ? 'The package suggests some; mise install gets them. ' : '') +
          'Switch it off if you do not want it, then restart the app.',
        'zh-Hans': '应用自带 mise，用它装的工具放在应用自己的数据目录、在沙盒里运行。' +
          (miseSuggestions ? '包里附带推荐工具，运行 mise install 安装。' : '') +
          '不想用时关掉，重启应用生效。',
      },
      args: ['--env=FLATPARK_MISE=off'],
      docs: 'docs/users/mise.md',
    });
  }
  if (sdkLauncher) {
    const branch = runtimeVersion ? ` (branch ${runtimeVersion})` : '';
    const branchZh = runtimeVersion ? `（分支 ${runtimeVersion}）` : '';
    out.push({
      id: 'sdk-extensions',
      source: 'sdk-extensions',
      title: { en: 'Use SDK extensions', 'zh-Hans': '启用 SDK 扩展' },
      detail: {
        en: `Makes Freedesktop SDK extensions${branch} available inside the sandbox. Install them in the same Flatpak ` +
          'installation as the app first; name several with commas, or * for all installed ones.',
        'zh-Hans': `让沙盒里能用 Freedesktop SDK 扩展${branchZh}。需先装在和应用相同的 Flatpak 安装里；多个用逗号分隔，* 表示全部已装的。`,
      },
      args: [],
      input: 'sdk-extensions',
    });
  }
  return out;
}
