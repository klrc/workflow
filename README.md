# Workflow

Workflow 是一款图形化 Markdown 编辑器。你可以在画布上组织章节、绘制流程图，也可以在右侧直接编辑 Markdown。两边的修改会实时同步。

![同一份文档的画布和 Markdown 原文](docs/workflow.png)

## 快速开始

从 [Releases](https://github.com/klrc/workflow/releases) 下载 macOS 版，解压后打开 Workflow。将一个 Markdown 文件拖入窗口，或从「文件」菜单打开[示例文档](godot/sample.md)。

单击卡片展开或收起章节，右键点击卡片编辑标题和正文。按 ⌘E 查看 Markdown 原文。

连线保存在文档的 Mermaid 流程图中。调整卡片位置、折叠章节和缩放画布都不会改动文件。

## 从源码构建

在 macOS 上安装 Xcode 命令行工具、Godot 4.7.2 和对应的导出模板。将 `godot` 加入 `PATH`，在仓库根目录运行以下命令。

```sh
./build.sh macOS
```

构建完成后，打开 `.local/runs/godot/build/Workflow.app`。

## 许可

[MIT](LICENSE)
