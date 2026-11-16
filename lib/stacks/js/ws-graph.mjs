#!/usr/bin/env node
// Workspace graph for agent-verify: which JS/TS packages exist, which a change affects, and
// which dependencies a branch adds, removes or changes. No dependencies beyond Node itself.
//
//   ws-graph.mjs packages <root>                      JSON: [{name, dir, deps, scripts, tsconfig}]
//   ws-graph.mjs affected <root> <changed-files>      "<dir>\t<reason>" per affected package
//   ws-graph.mjs deps-diff <root> <base-ref>          "<dir>\t<added|removed|changed>\t<dep>\t<from>\t<to>"
import { readFileSync, existsSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';

const [cmd, root, arg] = process.argv.slice(2);
if (!cmd || !root) { console.error('usage: ws-graph.mjs packages|affected|deps-diff <root> [arg]'); process.exit(2); }

const readJson = (p) => { try { return JSON.parse(readFileSync(p, 'utf8')); } catch { return null; } };

function workspacePatterns(dir) {
  const pats = [];
  const pw = join(dir, 'pnpm-workspace.yaml');
  if (existsSync(pw)) {
    let inPkgs = false;
    for (const line of readFileSync(pw, 'utf8').split('\n')) {
      if (/^packages\s*:/.test(line)) { inPkgs = true; continue; }
      if (inPkgs && /^\S/.test(line)) inPkgs = false;
      const m = inPkgs && line.match(/^\s*-\s*['"]?([^'"#]+?)['"]?\s*(#.*)?$/);
      if (m) pats.push(m[1].trim());
    }
  }
  const pkg = readJson(join(dir, 'package.json'));
  const ws = pkg && (Array.isArray(pkg.workspaces) ? pkg.workspaces : pkg.workspaces?.packages);
  if (Array.isArray(ws)) pats.push(...ws);
  return pats;
}

const SKIP_DIRS = new Set(['node_modules', '.git', '.agent', 'dist', 'build', '.next', '.turbo', 'coverage']);
function expand(rootDir, pattern) {
  const parts = pattern.replace(/^\.\//, '').replace(/\/$/, '').split('/');
  const out = [];
  const walk = (dir, i) => {
    if (i === parts.length) { if (existsSync(join(rootDir, dir, 'package.json'))) out.push(dir || '.'); return; }
    const part = parts[i];
    const subdirs = () => { try { return readdirSync(join(rootDir, dir)).filter((n) => !SKIP_DIRS.has(n) && !n.startsWith('.') && statSync(join(rootDir, dir, n)).isDirectory()); } catch { return []; } };
    if (part === '**') {
      walk(dir, i + 1);
      for (const n of subdirs()) walk(dir ? `${dir}/${n}` : n, i);
    } else if (part.includes('*')) {
      const re = new RegExp('^' + part.split('*').map((s) => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*') + '$');
      for (const n of subdirs()) if (re.test(n)) walk(dir ? `${dir}/${n}` : n, i + 1);
    } else {
      walk(dir ? `${dir}/${part}` : part, i + 1);
    }
  };
  walk('', 0);
  return out;
}

function packages(rootDir) {
  const pats = workspacePatterns(rootDir);
  let dirs;
  if (pats.length) {
    const inc = new Set(), exc = new Set();
    for (const p of pats) (p.startsWith('!') ? expand(rootDir, p.slice(1)).forEach((d) => exc.add(d)) : expand(rootDir, p).forEach((d) => inc.add(d)));
    dirs = [...inc].filter((d) => !exc.has(d) && d !== '.').sort();
  } else if (existsSync(join(rootDir, 'package.json'))) {
    dirs = ['.'];
  } else dirs = [];
  const list = dirs.map((dir) => {
    const pj = readJson(join(rootDir, dir, 'package.json')) || {};
    return {
      name: pj.name || dir, dir,
      allDeps: { ...pj.dependencies, ...pj.devDependencies, ...pj.peerDependencies, ...pj.optionalDependencies },
      scripts: Object.keys(pj.scripts || {}),
      tsconfig: existsSync(join(rootDir, dir, 'tsconfig.json')),
    };
  });
  const names = new Set(list.map((p) => p.name));
  return list.map(({ allDeps, ...p }) => ({ ...p, deps: Object.keys(allDeps).filter((d) => names.has(d) && d !== p.name) }));
}

const ROOT_TRIGGER = /^(package\.json|pnpm-lock\.yaml|package-lock\.json|yarn\.lock|bun\.lockb?|pnpm-workspace\.yaml|tsconfig[^/]*\.json|\.npmrc|\.nvmrc|\.node-version|\.tool-versions|\.?mise\.toml|turbo\.json|nx\.json|eslint\.config\.[a-z]+|\.eslintrc[^/]*|\.prettierrc[^/]*|prettier\.config\.[a-z]+|babel\.config\.[a-z]+|vitest\.(config|workspace)\.[a-z]+|jest\.config\.[a-z]+|biome\.jsonc?)$/;

function affected(rootDir, changedFile) {
  const pkgs = packages(rootDir);
  if (!pkgs.length) return [];
  const files = readFileSync(changedFile, 'utf8').split('\n').map((s) => s.trim()).filter(Boolean);
  const reason = new Map();
  const single = pkgs.length === 1 && pkgs[0].dir === '.';
  const byDepth = [...pkgs].sort((a, b) => b.dir.length - a.dir.length);
  for (const f of files) {
    if (single) { if (!reason.has('.')) reason.set('.', 'changed'); continue; }
    const owner = byDepth.find((p) => f === p.dir || f.startsWith(p.dir + '/'));
    if (owner) { if (!reason.has(owner.dir)) reason.set(owner.dir, 'changed'); continue; }
    if (ROOT_TRIGGER.test(f)) for (const p of pkgs) if (!reason.has(p.dir)) reason.set(p.dir, `root config changed (${f})`);
  }
  // Dependents, transitively: a change in packages/shared affects every app that uses it.
  const byName = new Map(pkgs.map((p) => [p.name, p]));
  let grew = true;
  while (grew) {
    grew = false;
    for (const p of pkgs) {
      if (reason.has(p.dir)) continue;
      const hit = p.deps.find((d) => reason.has(byName.get(d)?.dir));
      if (hit) { reason.set(p.dir, `depends on ${hit}`); grew = true; }
    }
  }
  return pkgs.filter((p) => reason.has(p.dir)).map((p) => `${p.dir}\t${reason.get(p.dir)}`);
}

function depsDiff(rootDir, base) {
  const out = [];
  for (const p of packages(rootDir)) {
    const rel = p.dir === '.' ? 'package.json' : `${p.dir}/package.json`;
    let old = {};
    try { old = JSON.parse(execFileSync('git', ['-C', rootDir, 'show', `${base}:${rel}`], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })); } catch { old = null; }
    const cur = readJson(join(rootDir, rel)) || {};
    const flat = (j) => ({ ...(j?.dependencies || {}), ...(j?.devDependencies || {}), ...(j?.peerDependencies || {}), ...(j?.optionalDependencies || {}) });
    if (old === null) { out.push(`${p.dir}\tnew-package\t${p.name}\t\t`); continue; }
    const a = flat(old), b = flat(cur);
    for (const k of Object.keys(b)) if (!(k in a)) out.push(`${p.dir}\tadded\t${k}\t\t${b[k]}`); else if (a[k] !== b[k]) out.push(`${p.dir}\tchanged\t${k}\t${a[k]}\t${b[k]}`);
    for (const k of Object.keys(a)) if (!(k in b)) out.push(`${p.dir}\tremoved\t${k}\t${a[k]}\t`);
  }
  return out;
}

try {
  if (cmd === 'packages') console.log(JSON.stringify(packages(root)));
  else if (cmd === 'affected') { const r = affected(root, arg); if (r.length) console.log(r.join('\n')); }
  else if (cmd === 'deps-diff') { const r = depsDiff(root, arg); if (r.length) console.log(r.join('\n')); }
  else { console.error(`unknown command ${cmd}`); process.exit(2); }
} catch (e) { console.error(`ws-graph: ${e.message}`); process.exit(1); }
