// Package the license notices shipped with the web editor's production dependencies.
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const root = fileURLToPath(new URL('../WebEditor/', import.meta.url));
const { packages } = JSON.parse(readFileSync(join(root, 'package-lock.json'), 'utf8'));
for (const [path, pkg] of Object.entries(packages)) {
  if (!path || pkg.dev) continue;
  const dir = join(root, path);
  const name = path.split('node_modules/').pop();
  console.log(`\n${name} ${pkg.version} (${pkg.license || 'see package'})\n`);
  const notices = readdirSync(dir, { withFileTypes: true }).filter(file =>
    file.isFile() && /^(licen[sc]e|copying|notice)([.-]|$)/i.test(file.name)
  );
  for (const notice of notices) console.log(readFileSync(join(dir, notice.name), 'utf8'));
  if (!notices.length) console.log(`https://www.npmjs.com/package/${name}/v/${pkg.version}`);
}
