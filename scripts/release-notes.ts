// Prints GitHub release notes (Markdown) for one version from src/content/releases.ts.
// Usage: npx tsx scripts/release-notes.ts 1.1.0
import { RELEASES, releaseMarkdown } from '../src/content/releases';
const v = (process.argv[2] || RELEASES[0].version).replace(/^v/, '');
const r = RELEASES.find((x) => x.version === v);
if (!r) { console.error(`No release ${v}. Known: ${RELEASES.map((x) => x.version).join(', ')}`); process.exit(1); }
process.stdout.write(releaseMarkdown(r) + '\n');
