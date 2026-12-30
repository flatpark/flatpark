#!/usr/bin/env bash
# scripts/upstream-watch.mjs: who counts, which bucket a report lands in, and
# that the digest it posts publicly can't ping or backlink anyone upstream.
# Offline: exercises the exported functions, not the network collectors.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"

skip_unless node

out="$(node --input-type=module -e '
import { classify, defuse, quietUrl, forgeOf, readDescriptor, render } from "'"$ROOT"'/scripts/upstream-watch.mjs";
const since = "2026-12-25T00:00:00Z";
const app = (upstreamFlatpak) => ({ id: "com.example.App", upstreamFlatpak });
const t = (author, at, text, assoc = "NONE") => ({ author, at, text, assoc });
const hit = (upstreamFlatpak, texts, created = "2026-12-25T10:00:00Z") =>
  ({ app: app(upstreamFlatpak), created, texts });
const cls = (h) => (classify(h, since) || { cls: "none" }).cls;

const r = [];
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "Installed from FlatPark")])));
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "OS: GNOME 51 (Flatpak runtime)")])));
r.push(cls(hit(true, [t("u", "2026-12-25T10:00:00Z", "0.18.0 via Flatpak")])));
// before the window
r.push(cls(hit(false, [t("u", "2026-12-24T10:00:00Z", "flatpak")], "2026-12-24T10:00:00Z")));
// our own notice, a bot, an upstream maintainer on their own Flatpak, a Flathub user
r.push(cls(hit(false, [t("jing2uo", "2026-12-25T10:00:00Z", "now on FlatPark")])));
r.push(cls(hit(false, [t("ci[bot]", "2026-12-25T10:00:00Z", "flatpak lane")])));
r.push(cls(hit(false, [t("dev", "2026-12-25T10:00:00Z", "flatpak CI matrix", "MEMBER")])));
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "running the Flathub flatpak")])));
// any reply in an issue we opened (our heads-up thread)
r.push(cls(hit(false, [t("jing2uo", "2026-12-20T10:00:00Z", "now on FlatPark"), t("dev", "2026-12-25T10:00:00Z", "fine with FlatPark", "OWNER")],
  "2026-12-20T10:00:00Z")));
// an upstream maintainer naming FlatPark still counts
r.push(cls(hit(false, [t("dev", "2026-12-25T10:00:00Z", "a FlatPark bug", "OWNER")])));
// another app Flatpak id; ours, a sub-id of ours, and D-Bus names are fine
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "Installation: Flatpak (com.brave.Browser)")])));
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "Flatpak `com.example.App`, also io.other.App")])));
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "flatpak run com.example.App.studio")])));
r.push(cls(hit(false, [t("u", "2026-12-25T10:00:00Z", "flatpak: org.freedesktop.portal.Secret missing")])));
// a fresh comment on an old issue
r.push(classify(hit(false, [t("a", "2026-01-01T00:00:00Z", "old"), t("u", "2026-12-25T11:00:00Z", "same on flatpak")],
  "2026-01-01T00:00:00Z"), since).kind);
console.log(r.join(" "));

console.log(defuse("ping @dev about #123 [x] a|b <img>"));
console.log(quietUrl("https://github.com/o/r/issues/1"), quietUrl("https://git.x.im/o/r/issues/1"));
console.log(JSON.stringify([forgeOf("https://github.com/o/r"), forgeOf("https://gitlab.gnome.org/a/b.git"),
  forgeOf("https://git.dinox.im/dinoxim/dinox"), forgeOf("https://www.wps.com/"),
  forgeOf("https://sourceforge.net/p/x/code/")]));
console.log(JSON.stringify(readDescriptor("id: a.b\nsource_url: https://github.com/o/r\nupstream:\n  # note\n  manifest: x.yml\npolicy:\n")),
  JSON.stringify(readDescriptor("id: a.b\nupstream:\n  proprietary: true\n")));
const md = render({ since, watched: 3, unwatched: ["x"], rows: [{ cls: "likely", ids: ["a.b"], title: "Crash @dev",
  url: "https://github.com/o/r/issues/9", kind: "new issue", state: "open", authors: ["u"], quote: "via flatpak, see #4 and https://github.com/o/r/issues/5" }] });
console.log(md.split("\n").filter((l) => l.startsWith("- [ ]") || l.startsWith("  >")).join("\n"));
')"
lines() { sed -n "$1p" <<<"$out"; }
has() { grep -qF -- "$2" <<<"$1" || { echo "FAIL $3: [$1] lacks [$2]"; exit 1; }; }

assert_eq "$(lines 1)" "strong likely ambiguous none none none none none none strong none likely likely likely new comment" "classification"
assert_eq "$(lines 2)" "ping @​dev about #​123 \\[x\\] a\\|b &lt;img>" "defuse"
assert_eq "$(lines 3)" "https://redirect.github.com/o/r/issues/1 https://git.x.im/o/r/issues/1" "quiet urls"
has "$(lines 4)" '{"kind":"github","host":"github.com","repo":"o/r"}' "github forge"
has "$(lines 4)" '{"kind":"gitlab","host":"gitlab.gnome.org","repo":"a/b"}' "gitlab forge"
has "$(lines 4)" '{"kind":"gitea","host":"git.dinox.im","repo":"dinoxim/dinox"}' "gitea forge"
has "$(lines 4)" 'null,null]' "download pages and sourceforge are not forges"
has "$(lines 5)" '"upstreamFlatpak":true' "upstream.manifest marks upstream's own Flatpak"
has "$(lines 5)" '"upstreamFlatpak":false}' "other upstream keys do not"
has "$(lines 6)" "- [ ] \`a.b\`: [Crash @​dev](https://redirect.github.com/o/r/issues/9)" "digest row"
has "$(lines 7)" "  > via flatpak, see #​4 and https://redirect.github.com/o/r/issues/5" "digest quote: no refs, no backlinks"

echo "$TEST_NAME: ok"
