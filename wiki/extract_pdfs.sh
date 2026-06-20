#!/bin/bash
# 批量提取PDF文本内容

WIKI_DIR="/Users/linwan/CodeProjects/my-synology-app/wiki"
DOCS_DIR="/Users/linwan/CodeProjects/my-synology-app/docs"

# 确保wiki目录存在
mkdir -p "$WIKI_DIR"

# 提取所有PDF文件
find "$DOCS_DIR" -name "*.pdf" -type f | while read pdf; do
    # 获取文件名（不含路径和扩展名）
    filename=$(basename "$pdf" .pdf)
    
    # 创建输出文件名（替换空格和特殊字符）
    output_name=$(echo "$filename" | sed 's/[^a-zA-Z0-9]/_/g' | sed 's/__*/_/g')
    
    echo "处理: $filename -> $output_name.txt"
    
    # 提取文本
    pdftotext -layout "$pdf" "$WIKI_DIR/${output_name}.txt"
    
    # 检查是否成功
    if [ $? -eq 0 ]; then
        echo "  ✓ 成功提取"
    else
        echo "  ✗ 提取失败"
    fi
done

echo "完成！"
