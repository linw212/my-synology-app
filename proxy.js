#!/usr/bin/env node

/**
 * 简单的 CORS 代理服务器
 * 用于开发环境，解决 Flutter Web 跨域问题
 *
 * 使用方式：node proxy.js
 * 然后在 Flutter 中将 API 地址改为 http://localhost:3001
 */

const http = require('http');
const https = require('https');
const url = require('url');
const fs = require('fs');

const PORT = 3001;
const LOG_FILE = '/tmp/synology_proxy.log';

// 清空旧日志
fs.writeFileSync(LOG_FILE, '');

function logToFile(line) {
  try {
    fs.appendFileSync(LOG_FILE, `[${new Date().toISOString()}] ${line}\n`);
  } catch (e) {}
}

const server = http.createServer((req, res) => {
  // 设置 CORS 头 - 必须最优先
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS, PUT, DELETE');
  res.setHeader('Access-Control-Allow-Headers', '*');
  res.setHeader('Access-Control-Allow-Credentials', 'true');
  res.setHeader('Access-Control-Max-Age', '86400');
  res.setHeader('Access-Control-Expose-Headers', '*');
  
  // 记录请求信息（调试用）
  console.log(`[Proxy] ${req.method} ${req.url}`);
  console.log(`[Proxy Headers]`, JSON.stringify(req.headers, null, 2));

  // 处理预检请求 - 立即返回
  if (req.method === 'OPTIONS') {
    res.writeHead(200);
    res.end();
    return;
  }

  // 使用 WHATWG URL API 解析请求 URL（更安全，正确处理编码）
  let targetUrl;
  try {
    const reqUrl = new URL(req.url, `http://${req.headers.host}`);
    targetUrl = reqUrl.searchParams.get('url');
  } catch (e) {
    // 回退到手动解析
    const urlStr = req.url;
    const queryStart = urlStr.indexOf('?');
    if (queryStart >= 0) {
      const queryString = urlStr.substring(queryStart + 1);
      const params = new URLSearchParams(queryString);
      targetUrl = params.get('url');
    }
  }

  if (!targetUrl) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Missing url parameter' }));
    return;
  }

  // 确保 targetUrl 被正确解码（URLSearchParams 会自动解码）
  console.log(`[Proxy Target] ${targetUrl}`);

  // 使用 WHATWG URL API 解析目标 URL
  let targetParsed;
  try {
    targetParsed = new URL(targetUrl);
  } catch (e) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Invalid target URL', details: e.message }));
    return;
  }
  const isHttps = targetParsed.protocol === 'https:';
  const httpModule = isHttps ? https : http;

  // 构建请求选项
  const options = {
    hostname: targetParsed.hostname,
    port: targetParsed.port || (isHttps ? 443 : 80),
    path: targetParsed.pathname + targetParsed.search, // 保留查询参数（包括编码的 #）
    method: req.method,
    headers: {
      ...req.headers,
      host: targetParsed.hostname,
    },
    // 忽略 SSL 证书错误（开发环境）
    rejectUnauthorized: false,
  };

  // 移除不需要转发的头
  delete options.headers['origin'];
  delete options.headers['referer'];
  delete options.headers['host'];
  delete options.headers['accept-encoding'];
  delete options.headers['content-length'];

  const proxyReq = httpModule.request(options, (proxyRes) => {
    console.log(`[Proxy Response] ${proxyRes.statusCode} from ${targetUrl}`);
    logToFile(`STATUS ${proxyRes.statusCode} URL ${targetUrl}`);

    // 设置 CORS 头
    proxyRes.headers['access-control-allow-origin'] = '*';
    proxyRes.headers['access-control-allow-methods'] = 'GET, POST, OPTIONS, PUT, DELETE';
    proxyRes.headers['access-control-allow-headers'] = '*';
    proxyRes.headers['access-control-allow-credentials'] = 'true';

    // 二进制安全转发：直接管道透传（图片/文件下载必须保留原始字节，
    // 之前按 UTF-8 字符串收发会损坏二进制内容）
    const contentType = proxyRes.headers['content-type'] || '';
    const isText = /json|text|html/i.test(contentType);
    if (isText) {
      // 文本响应才收集预览日志
      let preview = '';
      let total = 0;
      proxyRes.on('data', (chunk) => {
        total += chunk.length;
        if (preview.length < 2000) preview += chunk.toString();
      });
      proxyRes.on('end', () => {
        const shown = preview.length > 2000 ? preview.substring(0, 2000) + '...[truncated]' : preview;
        console.log(`[Proxy Body] ${shown}`);
        logToFile(`BODY ${shown}`);
      });
    }
    res.writeHead(proxyRes.statusCode, proxyRes.headers);
    proxyRes.pipe(res);
  });

  proxyReq.on('error', (error) => {
    console.error(`[Proxy Error] ${error.message} (code: ${error.code})`);
    res.writeHead(500, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: error.message, code: error.code }));
  });

  // 对于 GET 和 HEAD 请求，不需要 pipe 请求体
  if (req.method === 'GET' || req.method === 'HEAD') {
    proxyReq.end();
  } else {
    req.pipe(proxyReq);
  }
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`CORS Proxy Server running at http://0.0.0.0:${PORT}`);
  console.log(`Usage: http://<host>:${PORT}/?url=<target_url>`);
});
