#!/usr/bin/env node

/**
 * 本地开发 CORS 代理服务器
 * 用于开发环境，解决 Flutter Web 跨域问题
 *
 * 使用方式：
 *   node proxy.js
 *   PROXY_HOST=0.0.0.0 ALLOWED_HOSTS=nas.example.com,192.168.1.10 node proxy.js
 */

const http = require('http');
const https = require('https');
const fs = require('fs');

const PORT = Number(process.env.PROXY_PORT || 3001);
// 默认仅监听本机回环地址，防止局域网/公网被当成开放代理；需手机联调时显式传 PROXY_HOST=0.0.0.0
const BIND_HOST = process.env.PROXY_HOST || '127.0.0.1';
const ALLOWED_HOSTS = (process.env.ALLOWED_HOSTS || '')
  .split(',')
  .map((h) => h.trim().toLowerCase())
  .filter(Boolean);
const LOG_FILE = '/tmp/synology_proxy.log';

const SENSITIVE_KEYS = [
  'passwd',
  'password',
  'otp_code',
  'device_id',
  'device_token',
  'api_token',
  'token',
  'did',
  '_sid',
  'sid',
  'secret',
];

function maskSensitive(input) {
  let out = String(input || '');
  for (const key of SENSITIVE_KEYS) {
    out = out.replace(new RegExp(`(${key}=)([^&\s'"]+)`, 'gi'), '$1***');
    out = out.replace(new RegExp(`("${key}"\s*:\s*")([^"]*)(")`, 'gi'), '$1***$3');
  }
  return out;
}

// 清空旧日志
try {
  fs.writeFileSync(LOG_FILE, '');
} catch (_) {}

function logToFile(line) {
  try {
    fs.appendFileSync(LOG_FILE, `[${new Date().toISOString()}] ${maskSensitive(line)}
`);
  } catch (_) {}
}

function setCorsHeaders(req, headersObj) {
  const origin = req.headers.origin;
  if (origin) {
    headersObj['access-control-allow-origin'] = origin;
    headersObj['access-control-allow-credentials'] = 'true';
    headersObj['vary'] = 'Origin';
  } else {
    headersObj['access-control-allow-origin'] = '*';
  }
  headersObj['access-control-allow-methods'] = 'GET, POST, OPTIONS, PUT, DELETE';
  headersObj['access-control-allow-headers'] =
    req.headers['access-control-request-headers'] || '*';
  headersObj['access-control-max-age'] = '86400';
  headersObj['access-control-expose-headers'] = '*';
}

const server = http.createServer((req, res) => {
  const corsHeaders = {};
  setCorsHeaders(req, corsHeaders);
  for (const [k, v] of Object.entries(corsHeaders)) {
    res.setHeader(k, v);
  }

  console.log(`[Proxy] ${req.method} ${maskSensitive(req.url)}`);

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  let targetUrl;
  try {
    const reqUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    targetUrl = reqUrl.searchParams.get('url');
  } catch (_) {
    const queryStart = req.url.indexOf('?');
    if (queryStart >= 0) {
      const params = new URLSearchParams(req.url.substring(queryStart + 1));
      targetUrl = params.get('url');
    }
  }

  if (!targetUrl) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Missing url parameter' }));
    return;
  }

  let targetParsed;
  try {
    targetParsed = new URL(targetUrl);
  } catch (e) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Invalid target URL', details: e.message }));
    return;
  }

  // 仅允许 http/https 协议，防止 SSRF 访问非 HTTP 资源
  if (targetParsed.protocol !== 'http:' && targetParsed.protocol !== 'https:') {
    res.writeHead(403, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Unsupported protocol' }));
    return;
  }

  // 可选目标主机白名单校验
  if (
    ALLOWED_HOSTS.length > 0 &&
    !ALLOWED_HOSTS.includes(targetParsed.hostname.toLowerCase())
  ) {
    res.writeHead(403, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Target host not allowed' }));
    return;
  }

  console.log(`[Proxy Target] ${maskSensitive(targetUrl)}`);

  const isHttps = targetParsed.protocol === 'https:';
  const httpModule = isHttps ? https : http;

  const forwardHeaders = { ...req.headers };
  delete forwardHeaders['origin'];
  delete forwardHeaders['referer'];
  delete forwardHeaders['host'];
  delete forwardHeaders['accept-encoding'];
  delete forwardHeaders['content-length'];

  const options = {
    hostname: targetParsed.hostname,
    port: targetParsed.port || (isHttps ? 443 : 80),
    path: targetParsed.pathname + targetParsed.search,
    method: req.method,
    headers: forwardHeaders,
    // 仅在开发环境允许自签名证书（可通过 PROXY_STRICT_TLS=true 开启严格校验）
    rejectUnauthorized: process.env.PROXY_STRICT_TLS === 'true',
  };

  const proxyReq = httpModule.request(options, (proxyRes) => {
    console.log(
      `[Proxy Response] ${proxyRes.statusCode} from ${maskSensitive(targetUrl)}`
    );
    logToFile(`STATUS ${proxyRes.statusCode} URL ${targetUrl}`);

    const resHeaders = { ...proxyRes.headers };
    setCorsHeaders(req, resHeaders);

    const contentType = resHeaders['content-type'] || '';
    const isText = /json|text|html/i.test(contentType);
    if (isText) {
      let preview = '';
      proxyRes.on('data', (chunk) => {
        if (preview.length < 2000) preview += chunk.toString();
      });
      proxyRes.on('end', () => {
        const shown =
          preview.length > 2000
            ? preview.substring(0, 2000) + '...[truncated]'
            : preview;
        const masked = maskSensitive(shown);
        console.log(`[Proxy Body] ${masked}`);
        logToFile(`BODY ${masked}`);
      });
    }

    res.writeHead(proxyRes.statusCode, resHeaders);
    proxyRes.pipe(res);
  });

  proxyReq.on('error', (error) => {
    console.error(`[Proxy Error] ${error.message} (code: ${error.code})`);
    if (!res.headersSent) {
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: error.message, code: error.code }));
    }
  });

  if (req.method === 'GET' || req.method === 'HEAD') {
    proxyReq.end();
  } else {
    req.pipe(proxyReq);
  }
});

server.listen(PORT, BIND_HOST, () => {
  console.log(`CORS Proxy Server running at http://${BIND_HOST}:${PORT}`);
  if (ALLOWED_HOSTS.length > 0) {
    console.log(`Allowed target hosts: ${ALLOWED_HOSTS.join(', ')}`);
  }
});
