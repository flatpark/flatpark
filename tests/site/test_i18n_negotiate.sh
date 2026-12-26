#!/usr/bin/env bash
# Root-path language negotiation: which locale `/` serves for a given browser.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

out="$(node --input-type=module -e "
import { cookieLocale, localeForRequest, matchLocale, preferredLocale } from '$ROOT/site/src/i18n/negotiate.mjs';

const lines = [
  // Nothing to go on -> English, which is what crawlers get (they send no header).
  'empty=' + preferredLocale(''),
  'missing=' + preferredLocale(undefined),
  'wildcard=' + preferredLocale('*'),
  // The plain cases.
  'en=' + preferredLocale('en-US,en;q=0.9'),
  'zh-cn=' + preferredLocale('zh-CN,zh;q=0.9,en;q=0.8'),
  'zh-bare=' + preferredLocale('zh'),
  // Traditional regions have no locale of their own yet, so they land on the
  // only Chinese we ship rather than on English.
  'zh-tw=' + preferredLocale('zh-TW,zh;q=0.9'),
  'zh-hant=' + preferredLocale('zh-Hant'),
  // A language we do not ship at all stays English.
  'ja=' + preferredLocale('ja-JP,ja;q=0.9'),
  // A region we have no locale for lands on the one locale in that language.
  'de-at=' + preferredLocale('de-AT,de;q=0.9,en;q=0.5'),
  'pt-pt=' + preferredLocale('pt-PT'),
  'pt-br=' + preferredLocale('pt-BR,pt;q=0.9'),
  'es-419=' + preferredLocale('es-419,es;q=0.9'),
  'ja-then-fr=' + preferredLocale('ja,fr;q=0.8,en;q=0.5'),
  // q-order decides, not the order the tags appear in.
  'q-order=' + preferredLocale('en;q=0.3,zh-CN;q=0.9'),
  'q-zero=' + preferredLocale('zh-CN;q=0,ja;q=0.5'),
  // Case and stray whitespace are the browser's business, not ours.
  'sloppy=' + preferredLocale('  ZH-hans-cn ; q=0.8 , en ; q=0.2 '),
  // An explicit pick from the switcher outranks the browser, both ways.
  'cookie-en=' + localeForRequest({ acceptLanguage: 'zh-CN', cookieHeader: 'theme=dark; lang=en' }),
  'cookie-zh=' + localeForRequest({ acceptLanguage: 'en-US', cookieHeader: 'lang=zh-Hans' }),
  // A cookie naming something we do not ship is ignored, not trusted.
  'cookie-junk=' + localeForRequest({ acceptLanguage: 'zh-CN', cookieHeader: 'lang=../etc' }),
  'cookie-none=' + cookieLocale('theme=dark'),
  // The client-side hint asks matchLocale, which says 'nothing' rather than English.
  'match-ja=' + matchLocale('ja-JP,ja'),
  'match-empty=' + matchLocale(''),
  'match-wildcard=' + matchLocale('ja,*;q=0.1'),
  'match-de=' + matchLocale('ja,de-CH'),
];
console.log(lines.join('\n'));
")"

get() { printf '%s\n' "$out" | grep "^$1=" | cut -d= -f2-; }

assert_eq "$(get empty)" "en"
assert_eq "$(get missing)" "en"
assert_eq "$(get wildcard)" "en"
assert_eq "$(get en)" "en"
assert_eq "$(get zh-cn)" "zh-Hans"
assert_eq "$(get zh-bare)" "zh-Hans"
assert_eq "$(get zh-tw)" "zh-Hans"
assert_eq "$(get zh-hant)" "zh-Hans"
assert_eq "$(get ja)" "en"
assert_eq "$(get de-at)" "de"
assert_eq "$(get pt-pt)" "pt-BR"
assert_eq "$(get pt-br)" "pt-BR"
assert_eq "$(get es-419)" "es"
assert_eq "$(get ja-then-fr)" "fr"
assert_eq "$(get q-order)" "zh-Hans"
assert_eq "$(get q-zero)" "en"
assert_eq "$(get sloppy)" "zh-Hans"
assert_eq "$(get cookie-en)" "en"
assert_eq "$(get cookie-zh)" "zh-Hans"
assert_eq "$(get cookie-junk)" "zh-Hans"
assert_eq "$(get cookie-none)" "null"
assert_eq "$(get match-ja)" "null"
assert_eq "$(get match-empty)" "null"
assert_eq "$(get match-wildcard)" "en"
assert_eq "$(get match-de)" "de"

echo "test_i18n_negotiate: ok"
