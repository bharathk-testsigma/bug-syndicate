// Local HTTP server wrapping the same code the Netlify Function ships (server/http.ts).
// Used to run the contract tests against the real Postgres-backed backend.
// Usage: DATABASE_URL=postgres://... npx tsx scripts/serve-api.ts [port]
import http from 'node:http';
import { handleHttp } from '../server/http';

const port = Number(process.argv[2] || process.env.PORT || 8788);

// A Netlify Function instance handles one request at a time, and server/pg-storage.ts keeps
// per-request state (sandbox, transaction) at module level on that basis. This server does
// the same: requests run one after another, so two at once can't share that state.
let queue: Promise<unknown> = Promise.resolve();
function oneAtATime<T>(task: () => Promise<T>): Promise<T> {
  const run = queue.then(task, task);
  queue = run.catch(() => undefined);
  return run;
}

http
  .createServer(async (req, res) => {
    try {
      const chunks: Buffer[] = [];
      for await (const c of req) chunks.push(c as Buffer);
      const headers = new Headers();
      for (const [k, v] of Object.entries(req.headers)) {
        if (typeof v === 'string') headers.set(k, v);
        else if (Array.isArray(v)) headers.set(k, v.join(', '));
      }
      const r = new Request('http://localhost:' + port + (req.url || '/'), {
        method: req.method,
        headers,
        body: req.method === 'GET' || req.method === 'HEAD' ? undefined : Buffer.concat(chunks),
      });
      const out = await oneAtATime(() => handleHttp(r));
      res.writeHead(out.status, Object.fromEntries(out.headers.entries()));
      res.end(Buffer.from(await out.arrayBuffer()));
    } catch (e) {
      console.error(e);
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: { code: 'SERVER_ERROR', message: 'Something went wrong on our side. Please try again.' } }));
    }
  })
  .listen(port, () => console.log('bug-syndicate api on http://localhost:' + port + '/api'));
