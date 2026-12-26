const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { once } = require('node:events');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

test('代理透传登录表单和 OTP 请求头，日志不含请求参数或响应正文', { timeout: 10000 }, async (t) => {
  let received;
  const nas = http.createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    received = { body, headers: req.headers, method: req.method, url: req.url };
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ success: true, data: { sid: 'private-response' } }));
  });
  nas.listen(0, '127.0.0.1');
  await once(nas, 'listening');
  t.after(() => nas.close());

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'syno-proxy-'));
  const log = path.join(dir, 'proxy.log');
  const proxy = spawn(process.execPath, [path.join(__dirname, '..', 'proxy.js')], {
    env: {
      PROXY_HOST: '127.0.0.1', PROXY_PORT: '0', ALLOWED_HOSTS: '127.0.0.1',
      PROXY_LOG_FILE: log,
    },
  });
  t.after(async () => {
    if (proxy.kill()) await once(proxy, 'exit');
    fs.rmSync(dir, { recursive: true });
  });
  let output = '';
  proxy.stdout.on('data', (chunk) => { output += chunk; });
  proxy.stderr.on('data', (chunk) => { output += chunk; });
  await once(proxy.stdout, 'data');
  const origin = output.match(/http:\/\/127\.0\.0\.1:\d+/)[0];
  const target = `http://127.0.0.1:${nas.address().port}/webapi/auth.cgi?_sid=private-query`;
  const body = new URLSearchParams({ passwd: 'private-body&中文', otp_code: '012345' });
  const result = await fetch(`${origin}/?url=${encodeURIComponent(target)}`, {
    method: 'POST', body, headers: { 'X-SYNO-TOKEN': 'private-header' },
  });
  assert.equal((await result.json()).data.sid, 'private-response');
  assert.equal(received.body, body.toString());
  assert.equal(received.method, 'POST');
  assert.equal(received.headers['x-syno-token'], 'private-header');
  assert.equal(received.url, '/webapi/auth.cgi?_sid=private-query');
  const logs = output + fs.readFileSync(log, 'utf8');
  assert.match(logs, /STATUS 200 POST/);
  assert.doesNotMatch(logs, /private-|012345|passwd|_sid/);
});
