// Althaeion fork of Poki — name and identifiers (BRAND.md « If you publish a fork » 2.: another name, own bundle identifiers).
// Only what a person SEES changes: the app's display name, and « Poki » inside display calls (Text, Button, Label, titles,
// accessibility labels, prompts, alerts) and in the localized string catalogs' values. Code identifiers, URL schemes, protocol
// headers (X-Poki-…), logger subsystems and file names stay as they are: they are code, not brand, and changing them blind
// would break the app. Idempotent.   node scripts/althaeion-rebrand-text.mjs [write]
import fs from 'node:fs';
import path from 'node:path';
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Z]:)/, '$1')), '..');
const APP = path.join(ROOT, 'native', 'ios-app');
const ecrire = process.argv[2] === 'write';
let n = 0;
const changer = (f, fn) => { const a = fs.readFileSync(f, 'utf8'); const b = fn(a); if (a !== b) { n += 1; if (ecrire) fs.writeFileSync(f, b); console.log((ecrire ? 'ecrit ' : 'a changer ') + path.relative(ROOT, f)); } };

// 1. identifiers and display name (XcodeGen settings)
for (const f of ['project-base.yml', 'project.yml', 'project-external.yml'].map((x) => path.join(APP, x)).filter(fs.existsSync)) {
  changer(f, (s) => s
    .replace(/bundleIdPrefix: nz\.zheha\.poki/g, 'bundleIdPrefix: app.althaeion.agent')
    .replace(/POKI_BUNDLE_ID: nz\.zheha\.poki/g, 'POKI_BUNDLE_ID: app.althaeion.agent')
    .replace(/POKI_APP_GROUP: group\.nz\.zheha\.poki/g, 'POKI_APP_GROUP: group.app.althaeion.agent')
    .replace(/POKI_DISPLAY_NAME: Poki\b/g, 'POKI_DISPLAY_NAME: Althaeion Agent')
    .replace(/CFBundleDisplayName: Poki Local Connection/g, 'CFBundleDisplayName: Althaeion Agent Connection')
    .replace(/CFBundleDisplayName: Poki\b/g, 'CFBundleDisplayName: Althaeion Agent'));
}

// 2. Swift: « Poki » inside the string literal of a DISPLAY call only
const APPELS = /\b(Text|Button|Label|Toggle|Section|LabeledContent|Link|navigationTitle|accessibilityLabel|accessibilityHint|help|alert|confirmationDialog|TextField|prompt|ContentUnavailableView|String\(localized:)\s*\(\s*"((?:[^"\\]|\\.)*)"/g;
const nomVu = (t) => t.replace(/\bPoki’s\b/g, 'Althaeion’s').replace(/\bPoki's\b/g, "Althaeion's").replace(/\bPoki\b/g, 'Althaeion');
const swift = [];
(function parcourir(d) { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) { if (!/\.xcodeproj$|^build$/.test(e.name)) parcourir(p); } else if (p.endsWith('.swift') && !/Tests?\//.test(p.replace(/\\/g, '/'))) swift.push(p); } })(APP);
for (const f of swift) changer(f, (s) => s.replace(APPELS, (m, appel, texte) => (/\bPoki\b/.test(texte) && !/^X-Poki|poki:\/\//.test(texte) ? m.replace(`"${texte}"`, `"${nomVu(texte)}"`) : m)));

// 3. string catalogs (.xcstrings): the VALUES the person reads (the keys are code)
(function parcourir(d) { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) { if (!/\.xcodeproj$/.test(e.name)) parcourir(p); } else if (p.endsWith('.xcstrings')) changer(p, (s) => s.replace(/("value"\s*:\s*")((?:[^"\\]|\\.)*)"/g, (m, a, v) => a + nomVu(v) + '"')); } })(APP);

console.log(`${n} fichier(s) ${ecrire ? 'ecrits' : 'a changer'}`);
