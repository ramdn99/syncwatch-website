// node scripts/cdp.mjs <port> <expression>: evaluates the expression in the SyncWatch main page (not the
// hidden bridge page) through the WebView2 DevTools port that scripts/capture.ps1 opens, and prints
// the result as JSON. Used only by capture.ps1.
const [port, expr] = process.argv.slice(2);
const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = list.find(t => t.type === 'page' && !/bridge/i.test(t.url)) ;
if (!page) { console.log(JSON.stringify(list.map(t => [t.type, t.url]))); process.exit(2); }
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: expr, awaitPromise: true, returnByValue: true } }));
ws.addEventListener('message', (e) => {
  const m = JSON.parse(e.data);
  if (m.id !== 1) return;
  const r = m.result?.result;
  console.log(m.result?.exceptionDetails ? 'EXC ' + JSON.stringify(m.result.exceptionDetails.exception?.description ?? m.result.exceptionDetails) : JSON.stringify(r?.value ?? r));
  ws.close(); process.exit(0);
});
