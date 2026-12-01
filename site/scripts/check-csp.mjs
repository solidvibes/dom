// Copy to scripts/check-csp.mjs; run after write-headers.mjs. Fails the build on a weak policy
// or anything inline the policy would block.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const headers = readFileSync('dist/_headers', 'utf8');
const policy = headers.match(/Content-Security-Policy: (.*)/)?.[1] ?? '';

function htmlFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return htmlFiles(path);
    return path.endsWith('.html') ? [path] : [];
  });
}

const problems = [];
if (!policy) problems.push('dist/_headers has no Content-Security-Policy');
if (/'unsafe-inline'|'unsafe-eval'/.test(policy)) problems.push('CSP allows unsafe-inline or unsafe-eval');

for (const file of htmlFiles('dist')) {
  const html = readFileSync(file, 'utf8');
  // JSON-LD is data the browser never runs, so CSP doesn't apply to it.
  const inlineScripts = [...html.matchAll(/<script\b(?![^>]*\bsrc=)(?![^>]*\btype="application\/ld\+json")[^>]*>/g)];
  if (inlineScripts.length > 0) problems.push(`${file}: ${inlineScripts.length} inline script(s)`);
  if (/<style\b/.test(html)) problems.push(`${file}: inline <style>`);
  if (/\sstyle="/.test(html)) problems.push(`${file}: inline style attribute`);
  if (/\son[a-z]+="/.test(html)) problems.push(`${file}: inline event handler`);
}

if (problems.length > 0) {
  console.error(`CSP check failed:\n${problems.map((p) => `- ${p}`).join('\n')}`);
  process.exit(1);
}
console.log('CSP check passed.');
