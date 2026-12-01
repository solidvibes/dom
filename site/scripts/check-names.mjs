// Fails the build if "Dom Sorter", or a name listed in the gitignored scripts/private-names.txt (one per line), reaches dist/.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const privateNames = new URL('./private-names.txt', import.meta.url);
const names = existsSync(privateNames)
  ? readFileSync(privateNames, 'utf8').split('\n').map((line) => line.trim()).filter(Boolean)
  : [];
const escape = (name) => name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const banned = new RegExp(['Dom Sorter', ...names].map(escape).join('|'), 'i');
const textFile = /\.(html|xml|txt|json|svg|css|webmanifest)$/;

function files(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    return entry.isDirectory() ? files(path) : [path];
  });
}

const problems = files('dist')
  .filter((file) => textFile.test(file))
  .filter((file) => banned.test(readFileSync(file, 'utf8')));

if (problems.length > 0) {
  console.error(`Name check failed in:\n${problems.map((p) => `- ${p}`).join('\n')}`);
  process.exit(1);
}
console.log('Name check passed.');
