# 群晖开发指南

## 开发环境准备

### 系统要求
- DSM 7.0+ 或 6.0+
- 开发工具: Node.js, PHP, Python, C/C++
- 版本控制: Git

### 开发工具安装
```bash
# 安装Node.js
curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
sudo apt-get install -y nodejs

# 安装PHP
sudo apt-get install php php-cli php-mbstring php-xml php-curl

# 安装Python
sudo apt-get install python3 python3-pip
```

## 包开发流程

### 1. 创建包结构
```
mypackage/
├── INFO                    # 包信息文件
├── PACKAGE_ICON.PNG       # 包图标
├── PACKAGE_ICON_256.PNG   # 包图标(256x256)
├── scripts/               # 脚本目录
│   ├── preinst           # 安装前脚本
│   ├── postinst          # 安装后脚本
│   ├── preuninst         # 卸载前脚本
│   ├── postuninst        # 卸载后脚本
│   ├── start             # 启动脚本
│   └── stop              # 停止脚本
├── conf/                  # 配置文件
│   ├── privilege          # 权限配置
│   └── resource           # 资源配置
├── ui/                    # Web界面
│   ├── index.html
│   ├── css/
│   └── js/
└── package.tgz            # 包内容压缩文件
```

### 2. INFO 文件示例
```ini
package="mypackage"
version="1.0.0-0001"
os_min_ver="7.0-40000"
description="My Custom Package"
maintainer="Your Name"
maintainer_url="https://example.com"
arch="apollolake"
dsmuidir="ui"
dsmappname="com.example.mypackage"
startable="yes"
```

### 3. 脚本示例

#### start 脚本
```bash
#!/bin/bash

# 包启动脚本
PACKAGE="mypackage"
PACKAGE_DIR="/var/packages/${PACKAGE}/target"

# 启动服务
${PACKAGE_DIR}/bin/start.sh

echo "Package ${PACKAGE} started"
```

#### stop 脚本
```bash
#!/bin/bash

# 包停止脚本
PACKAGE="mypackage"
PACKAGE_DIR="/var/packages/${PACKAGE}/target"

# 停止服务
${PACKAGE_DIR}/bin/stop.sh

echo "Package ${PACKAGE} stopped"
```

## Web界面开发

### 1. 基本HTML结构
```html
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>My Package</title>
    <link rel="stylesheet" href="css/style.css">
</head>
<body>
    <div id="app">
        <h1>My Package</h1>
        <div id="content"></div>
    </div>
    <script src="js/app.js"></script>
</body>
</html>
```

### 2. CSS样式
```css
body {
    font-family: "Segoe UI", Tahoma, Geneva, Verdana, sans-serif;
    margin: 0;
    padding: 20px;
    background-color: #f5f5f5;
}

.container {
    max-width: 1200px;
    margin: 0 auto;
    background: white;
    padding: 20px;
    border-radius: 8px;
    box-shadow: 0 2px 10px rgba(0,0,0,0.1);
}
```

### 3. JavaScript交互
```javascript
// 调用DSM API
function callDSMAPI(api, method, params = {}) {
    const url = `/webapi/entry.cgi?api=${api}&version=1&method=${method}`;
    
    return fetch(url, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: new URLSearchParams(params)
    })
    .then(response => response.json());
}

// 示例：获取系统信息
callDSMAPI('SYNO.Core.System', 'sys_info')
    .then(data => {
        console.log('系统信息:', data);
    });
```

## Docker包开发

### 1. Dockerfile示例
```dockerfile
FROM ubuntu:20.04

RUN apt-get update && apt-get install -y \
    nginx \
    php-fpm \
    && rm -rf /var/lib/apt/lists/*

COPY nginx.conf /etc/nginx/nginx.conf
COPY php.ini /etc/php/7.4/fpm/php.ini

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
```

### 2. docker-compose.yml
```yaml
version: '3.8'

services:
  web:
    build: .
    ports:
      - "8080:80"
    volumes:
      - ./html:/var/www/html
    restart: unless-stopped
```

## API开发最佳实践

### 1. 错误处理
```php
<?php
function handleAPIError($code, $message) {
    http_response_code(400);
    echo json_encode([
        'success' => false,
        'error' => [
            'code' => $code,
            'message' => $message
        ]
    ]);
    exit;
}

// 使用示例
if (!isset($_POST['username'])) {
    handleAPIError(1001, '用户名不能为空');
}
?>
```

### 2. 安全认证
```javascript
// 安全的认证流程
async function secureLogin(username, password) {
    // 1. 获取加密公钥
    const keyResponse = await fetch('/webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=get_key');
    const keyData = await keyResponse.json();
    
    // 2. 加密密码
    const encryptedPassword = encryptPassword(password, keyData.data.public_key);
    
    // 3. 登录
    const loginResponse = await fetch('/webapi/auth.cgi?' + 
        'api=SYNO.API.Auth&version=3&method=login&' +
        `account=${username}&passwd=${encryptedPassword}&format=sid`);
    
    return await loginResponse.json();
}
```

### 3. 文件上传处理
```python
from flask import Flask, request, jsonify
import os

app = Flask(__name__)

@app.route('/upload', methods=['POST'])
def upload_file():
    if 'file' not in request.files:
        return jsonify({'error': 'No file provided'}), 400
    
    file = request.files['file']
    if file.filename == '':
        return jsonify({'error': 'No file selected'}), 400
    
    # 保存文件
    upload_dir = '/volume1/uploads'
    os.makedirs(upload_dir, exist_ok=True)
    file.save(os.path.join(upload_dir, file.filename))
    
    return jsonify({'success': True, 'filename': file.filename})
```

## 调试和测试

### 1. 日志记录
```bash
#!/bin/bash

LOG_FILE="/var/log/mypackage.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

log "Package started"
log "Processing request..."
```

### 2. 单元测试
```javascript
// 使用Jest进行测试
describe('DSM API', () => {
    test('should get API info', async () => {
        const response = await fetch('http://localhost:5000/webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query');
        const data = await response.json();
        
        expect(data.success).toBe(true);
        expect(data.data).toBeDefined();
    });
});
```

### 3. 集成测试
```bash
#!/bin/bash

# 测试包安装
synopkg install mypackage.spk
if [ $? -ne 0 ]; then
    echo "安装失败"
    exit 1
fi

# 测试包启动
synopkg start mypackage
if [ $? -ne 0 ]; then
    echo "启动失败"
    exit 1
fi

# 测试API
curl -s "http://localhost:5000/webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query" | jq .

# 测试包停止
synopkg stop mypackage

# 测试包卸载
synopkg uninstall mypackage

echo "所有测试通过"
```

## 发布流程

### 1. 打包
```bash
# 创建SPK文件
tar -czf mypackage.spk \
    INFO \
    PACKAGE_ICON.PNG \
    PACKAGE_ICON_256.PNG \
    scripts/ \
    conf/ \
    ui/ \
    package.tgz
```

### 2. 签名
```bash
# 使用Synology签名工具
synopkg sign mypackage.spk
```

### 3. 发布到社区
1. 注册Synology开发者账号
2. 上传SPK文件到Package Center
3. 填写包描述和截图
4. 等待审核

## 常见问题解决

### 1. 权限问题
```bash
# 设置正确的文件权限
chmod 755 scripts/*
chown -R root:root /var/packages/mypackage/
```

### 2. 端口冲突
```bash
# 检查端口占用
netstat -tulpn | grep :80

# 修改配置使用其他端口
sed -i 's/listen 80/listen 8080/' /etc/nginx/nginx.conf
```

### 3. 服务无法启动
```bash
# 检查日志
tail -f /var/log/messages

# 检查配置文件语法
nginx -t
php -l /etc/php.ini
```

## 性能优化

### 1. 缓存策略
```javascript
// 使用localStorage缓存
function cacheData(key, data, ttl = 3600) {
    const item = {
        data: data,
        timestamp: Date.now(),
        ttl: ttl * 1000
    };
    localStorage.setItem(key, JSON.stringify(item));
}

function getCachedData(key) {
    const item = JSON.parse(localStorage.getItem(key));
    if (!item) return null;
    
    if (Date.now() - item.timestamp > item.ttl) {
        localStorage.removeItem(key);
        return null;
    }
    
    return item.data;
}
```

### 2. 数据库优化
```sql
-- 创建索引
CREATE INDEX idx_filename ON files(filename);
CREATE INDEX idx_upload_date ON files(upload_date);

-- 查询优化
SELECT * FROM files 
WHERE filename LIKE '%.jpg' 
ORDER BY upload_date DESC 
LIMIT 100;
```

## 安全建议

1. **输入验证**: 验证所有用户输入
2. **SQL注入防护**: 使用参数化查询
3. **XSS防护**: 对输出进行HTML编码
4. **CSRF防护**: 使用CSRF令牌
5. **文件上传安全**: 验证文件类型和大小
6. **权限控制**: 最小权限原则

---

[返回目录](README.md)
