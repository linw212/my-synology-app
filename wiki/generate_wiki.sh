#!/bin/bash
# 为每个文档生成wiki页面

WIKI_DIR="/Users/linwan/CodeProjects/my-synology-app/wiki"

# 文档列表和描述
declare -A docs=(
    ["DSM_Developer_Guide_7_enu"]="DSM 7.0 开发者指南（英文）"
    ["DSM_Developer_Guide_6_0"]="DSM 6.0 开发者指南"
    ["Synology_SSO_API_Guide"]="SSO 单点登录 API 开发指南"
    ["DSM_Login_Web_API_Guide_enu"]="DSM 登录 Web API 指南"
    ["Developer_Guide_to_File_Hosting_Module"]="文件托管模块开发指南"
    ["Synology_File_Station_API_Guide"]="File Station API 详细指南"
    ["Synology_Download_Station_Web_API"]="Download Station Web API"
    ["Synology_Video_Station_API_enu"]="Video Station API"
    ["DLM_Guide"]="下载管理器指南"
    ["AS_Guide"]="应用服务指南"
    ["Syno_UsersGuide_NAServer_7_4_chs"]="群晖 NAS 用户指南（中文）"
)

# 为每个文档创建wiki页面
for doc in "${!docs[@]}"; do
    description="${docs[$doc]}"
    txt_file="$WIKI_DIR/${doc}.txt"
    md_file="$WIKI_DIR/${doc}.md"
    
    if [ -f "$txt_file" ]; then
        echo "生成: ${doc}.md"
        
        # 创建markdown文件
        cat > "$md_file" << EOF
# ${description}

## 文档信息
- **来源**: 群晖官方文档
- **文件**: ${doc}.pdf
- **提取时间**: $(date '+%Y-%m-%d %H:%M:%S')

## 内容摘要
$(head -200 "$txt_file" | sed 's/^/> /')

## 完整内容

$(cat "$txt_file")

---

[返回目录](README.md)
