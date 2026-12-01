## Context

利用 AuraCursor 自研纯 Swift `SvgParser` 与 `SvgFile.renderMultiScale`，直接以 Swift 静态字符串内嵌极简几何 SVG 矢量光标，无需额外资源文件拷贝或网络下载，体积仅数 KB。

## Decisions

1. **原创几何矢量设计**：所有 SVG 使用标准 `viewBox="0 0 32 32"`、`path` / `line` / `circle` 与 `data-hotspot-x` / `data-hotspot-y` 属性，不依赖任何外部字体或第三方素材，遵循项目 GPL-3.0 开源协议。
2. **两套高对比主题**：
   - `Aura Studio Light`：纯白填充（`#FFFFFF`）+ 深曜石描边（`#14181F`）+ 钴蓝点缀（`#2F7CF6`），适配深色或彩色壁纸。
   - `Aura Studio Dark`：曜石填充（`#14181F`）+ 纯白描边（`#FFFFFF`）+ 矢量紫点缀（`#8B5CF6`），适配浅色工作区。
3. **幂等入库**：复用 `library.addPackEntries(packName:schemeName:items:)`，重复载入自动命中 SHA-256 去重并保留用户后续的热点、着色等自定义调整。
