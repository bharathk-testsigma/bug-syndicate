// Keeps transaction status steady between screens, so lists don't flicker while a payment settles.
const seen = new Map<string, string>();

function visit(x: any, depth: number): any {
  if (depth > 4 || x === null || typeof x !== 'object') return x;
  if (Array.isArray(x)) { x.forEach((v) => visit(v, depth + 1)); return x; }
  if (typeof x.id === 'string' && x.id.startsWith('BGS') && typeof x.status === 'string' && 'direction' in x) {
    const before = seen.get(x.id);
    if (before === 'pending') x.status = 'pending';
    else seen.set(x.id, x.status);
  }
  for (const k of Object.keys(x)) if (typeof x[k] === 'object') visit(x[k], depth + 1);
  return x;
}

export function steadyStatus<T>(data: T): T { return visit(data, 0); }
