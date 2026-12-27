// FLATPARK_DROP / FLATPARK_ADD: where a package's finish-args deliberately
// differ from the upstream Flatpak manifest named in flatpark.yml
// (upstream.manifest), written in the finish-args they explain:
//
//   finish-args:
//     # FLATPARK_DROP: Upstream grants the full x11 socket, which sets DISPLAY
//     # in a Wayland session too and keeps the app on XWayland (flatpark#1821).
//     # - --socket=x11
//     # FLATPARK_ADD: X11 only in an X11 session; native Wayland elsewhere.
//     - --socket=fallback-x11
//
// FLATPARK_DROP: upstream grants it, this package does not. The reason
// follows the colon (more comment lines may continue it), then upstream's
// finish-args, commented out, one or more lines of `# - --arg`.
// FLATPARK_ADD: this package grants it, upstream does not. The reason, then
// the one finish-arg it covers on the next line, `- --arg`; two added
// finish-args take a directive each.
//
// Strict on purpose, so a typo cannot pass for an ordinary comment: a
// commented-out finish-arg without FLATPARK_DROP above it, a directive with
// no reason or no finish-arg under it, and any other line that names
// FLATPARK_DROP or FLATPARK_ADD (in any case or spelling) are errors.
// scripts/update/check-upstream-manifests.mjs treats the arguments as accepted;
// scripts/audit-descriptor.mjs fails on the errors.

const DIRECTIVE = /^#\s*FLATPARK_(DROP|ADD):(.*)$/;
const COMMENTED_ARG = /^#\s*-\s+(--\S+)\s*$/;

function unquote(v) {
  v = v.replace(/\s+#.*$/, '').trim();
  if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) return v.slice(1, -1);
  return v;
}

function indentOf(line) {
  return line.length - line.trimStart().length;
}

// Returns { drop, add, errors }: drop and add are finish-args, errors are
// strings with the manifest line number.
export function parseDirectives(text) {
  const drop = [];
  const add = [];
  const errors = [];
  const finish = new Set();
  const lines = text.split('\n').map((l) => l.replace(/\r$/, ''));
  let inFinish = false;
  let finishIndent = null;
  // The directive being read: { kind, n, phase: 'reason' | 'items', count }.
  let open = null;

  const close = () => {
    if (open && !open.count) {
      errors.push(open.kind === 'DROP'
        ? `line ${open.n}: FLATPARK_DROP needs upstream's finish-arg under its reason, commented out as "# - --arg"`
        : `line ${open.n}: FLATPARK_ADD needs the finish-arg it covers under its reason, as "- --arg"`);
    }
    open = null;
  };

  lines.forEach((line, i) => {
    const n = i + 1;
    const s = line.trim();
    if (!s) return;
    const indent = indentOf(line);
    const comment = s.startsWith('#');

    if (!comment && indent === 0) {
      close();
      inFinish = /^finish-args:\s*$/.test(s);
      finishIndent = null;
      return;
    }
    if (!comment && inFinish) {
      if (finishIndent === null) finishIndent = indent;
      if (indent < finishIndent) {
        close();
        inFinish = false;
      }
    }

    const directive = comment ? s.match(DIRECTIVE) : null;
    if (directive) {
      close();
      if (!inFinish) {
        errors.push(`line ${n}: FLATPARK_${directive[1]} belongs inside finish-args`);
        return;
      }
      if (!directive[2].trim()) errors.push(`line ${n}: FLATPARK_${directive[1]} needs a reason after the colon`);
      open = { kind: directive[1], n, phase: 'reason', count: 0 };
      return;
    }
    if (/FLATPARK[\s_-]*(DROP|ADD)/i.test(s)) {
      close();
      errors.push(`line ${n}: malformed directive, expected "# FLATPARK_DROP: <reason>" or "# FLATPARK_ADD: <reason>": ${s}`);
      return;
    }
    if (!inFinish) return;

    const commented = comment ? s.match(COMMENTED_ARG) : null;
    const item = !comment && indent === finishIndent && s.startsWith('- ') ? unquote(s.slice(2)) : null;
    if (item !== null) finish.add(item);

    if (open && open.kind === 'DROP' && commented) {
      open.phase = 'items';
      open.count += 1;
      drop.push(commented[1]);
      return;
    }
    if (open && open.kind === 'ADD' && item !== null && open.phase === 'reason') {
      open.count += 1;
      add.push(item);
      close();
      return;
    }
    if (open && open.phase === 'reason' && comment && !commented) return; // reason continues
    close();
    if (commented) errors.push(`line ${n}: commented-out finish-arg ${commented[1]} needs "# FLATPARK_DROP: <reason>" above it`);
  });
  close();

  for (const arg of drop) {
    if (finish.has(arg)) errors.push(`FLATPARK_DROP ${arg}, but finish-args still grants it`);
  }
  const seen = new Set();
  for (const arg of [...drop, ...add]) {
    if (seen.has(arg)) errors.push(`${arg} is named by more than one FLATPARK_ directive`);
    seen.add(arg);
  }
  return { drop, add, errors };
}
