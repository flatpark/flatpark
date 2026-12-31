#!/usr/bin/env bash
# The app page's optional-override commands (site/src/lib/override-cmd.mjs):
# the command that turns an entry on, the one that restores the default, and
# the shared components' entries the catalog adds (component-overrides.mjs).
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

node --input-type=module -e "
import assert from 'node:assert/strict';
import { entryArgs, narrowedKeys, overrideCommand, overrideKind, permissionKey, undoArgs } from '$ROOT/site/src/lib/override-cmd.mjs';
import { componentOverrides } from '$ROOT/scripts/lib/component-overrides.mjs';

// Kinds: only taking grants away narrows; a component's entry is a tool.
assert.equal(overrideKind({ args: ['--nofilesystem=home', '--filesystem=~/.claude:create'] }), 'narrow');
assert.equal(overrideKind({ args: ['--device=all', '--talk-name=org.freedesktop.Flatpak'] }), 'enable');
assert.equal(overrideKind({ args: ['--env=FLATPARK_MISE=off'], source: 'mise' }), 'tool');

// A grant is undone flag by flag, mode dropped.
assert.deepEqual(
  undoArgs(['--device=all', '--filesystem=host-os:ro', '--talk-name=org.freedesktop.Flatpak', '--socket=x11', '--share=network']),
  ['--nodevice=all', '--nofilesystem=host-os', '--no-talk-name=org.freedesktop.Flatpak', '--nosocket=x11', '--unshare=network'],
);
// Narrowing gives back only what it took: denying the kept folders would hide
// them from an app that had them through home.
const narrow = { args: ['--nofilesystem=home', '--filesystem=~/.claude:create'], input: 'folders' };
const args = entryArgs(narrow, '~/Projects ~/work', '<folder>');
assert.deepEqual(args, ['--nofilesystem=home', '--filesystem=~/.claude:create', '--filesystem=~/Projects', '--filesystem=~/work']);
assert.deepEqual(undoArgs(args), ['--filesystem=home']);
// Nothing typed: the placeholder stands in, quoted for the shell.
assert.deepEqual(entryArgs(narrow, '  ', '<folder>').slice(-1), ['--filesystem=<folder>']);
assert.equal(overrideCommand(['--filesystem=<folder>'], 'com.example.App'), \"flatpak override --user '--filesystem=<folder>' com.example.App\");
assert.equal(overrideCommand(['--nofilesystem=home', '--filesystem=~/x'], 'com.example.App', { wrap: true }),
  'flatpak override --user \\\\\n  --nofilesystem=home \\\\\n  --filesystem=~/x \\\\\n  com.example.App');

// A variable the package sets goes back to the package's value, not away.
assert.deepEqual(undoArgs(['--env=WEBKIT_DISABLE_DMABUF_RENDERER=0'], { WEBKIT_DISABLE_DMABUF_RENDERER: '1' }),
  ['--env=WEBKIT_DISABLE_DMABUF_RENDERER=1']);
assert.deepEqual(undoArgs(['--env=FLATPARK_MISE=off']), ['--unset-env=FLATPARK_MISE']);

// SDK extensions: the names typed become the variable.
assert.deepEqual(entryArgs({ args: [], input: 'sdk-extensions' }, 'vala,rust-stable', '<extension>'),
  ['--env=FLATPAK_ENABLE_SDK_EXT=vala,rust-stable']);

// The permissions row links a default grant to the entry that narrows it.
assert.deepEqual(narrowedKeys(narrow), ['filesystem=home']);
assert.equal(permissionKey({ flag: 'filesystem', value: 'home' }), 'filesystem=home');
assert.equal(permissionKey({ flag: 'device', value: 'all' }), 'device=all');

// Components: mise and the SDK launcher bring their own entries.
assert.deepEqual(componentOverrides({}), []);
const both = componentOverrides({ uses: [{ id: 'org.flatpark.Mise' }], sdkLauncher: true, runtimeVersion: '26.08' });
assert.deepEqual(both.map((o) => [o.id, o.source, o.input ?? null]), [['mise-off', 'mise', null], ['sdk-extensions', 'sdk-extensions', 'sdk-extensions']]);
assert.match(both[1].detail.en, /branch 26\.08/);
assert.doesNotMatch(both[0].detail.en, /mise install/);
assert.match(componentOverrides({ uses: [{ id: 'org.flatpark.Mise' }], miseSuggestions: true })[0].detail.en, /mise install/);
"

echo "test_override_cmd: ok"
