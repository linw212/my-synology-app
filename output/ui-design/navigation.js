// My Synology NAS - 页面跳转功能

// 页面跳转函数
function navigateTo(page) {
    switch(page) {
        case 'home':
            window.location.href = 'dashboard.html';
            break;
        case 'files':
            window.location.href = 'files.html';
            break;
        case 'gallery':
            window.location.href = 'gallery.html';
            break;
        case 'downloads':
            window.location.href = 'downloads.html';
            break;
        case 'profile':
            window.location.href = 'profile.html';
            break;
        case 'performance':
            window.location.href = 'performance.html';
            break;
        case 'all-apps':
            window.location.href = 'all-apps.html';
            break;
        default:
            console.log('Unknown page:', page);
    }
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