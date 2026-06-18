// My Synology NAS - 页面跳转功能

// 页面跳转函数
function navigateTo(page, tab) {
    let url = '';
    switch(page) {
        case 'home':
            url = 'dashboard.html';
            break;
        case 'files':
            url = 'files.html';
            break;
        case 'gallery':
            url = 'gallery.html';
            break;
        case 'downloads':
            url = 'downloads.html';
            break;
        case 'profile':
            url = 'profile.html';
            break;
        case 'performance':
            url = 'performance.html';
            break;
        case 'all-apps':
            url = 'all-apps.html';
            break;
        default:
            console.log('Unknown page:', page);
            return;
    }
    
    // 如果有tab参数，添加到URL
    if (tab) {
        url += '?tab=' + tab;
    }
    
    window.location.href = url;
}

// 返回上一页
function goBack() {
    window.history.back();
}

// 主题切换
function setTheme(theme, event) {
    if (event) {
        document.querySelectorAll('.theme-btn').forEach(btn => btn.classList.remove('active'));
        event.target.classList.add('active');
    }

    if (theme === 'auto') {
        const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
        document.documentElement.setAttribute('data-theme', prefersDark ? 'dark' : 'light');
    } else {
        document.documentElement.setAttribute('data-theme', theme);
    }
}

// 初始化主题
function initTheme() {
    const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
    document.documentElement.setAttribute('data-theme', prefersDark ? 'dark' : 'light');

    // 默认选中"自动"按钮
    document.querySelectorAll('.theme-btn').forEach(btn => {
        btn.classList.remove('active');
        if (btn.textContent.includes('自动')) {
            btn.classList.add('active');
        }
    });

    // 监听系统主题变化
    window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', e => {
        const activeBtn = document.querySelector('.theme-btn.active');
        if (activeBtn && activeBtn.textContent.includes('自动')) {
            document.documentElement.setAttribute('data-theme', e.matches ? 'dark' : 'light');
        }
    });
}

// 页面加载时初始化
document.addEventListener('DOMContentLoaded', function() {
    initTheme();
});