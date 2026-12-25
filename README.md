# Workflow

![Language](https://img.shields.io/badge/language-Godot4.7.2-8A2BE2)
![Build](https://img.shields.io/badge/build-passing-brightgreen)
![AIDME](https://img.shields.io/badge/AIDME-v0.0.1-007EC6?style=flat&labelColor=555555&logo=data%3Aimage%2Fsvg%2Bxml%3Bbase64%2CPHN2ZyBmaWxsPSIjRkZGRkZGIiBmaWxsLXJ1bGU9ImV2ZW5vZGQiIGhlaWdodD0iMjQiIHN0eWxlPSJmbGV4Om5vbmU7bGluZS1oZWlnaHQ6MSIgdmlld0JveD0iMCAwIDI0IDI0IiB3aWR0aD0iMjQiIHhtbG5zPSJodHRwOi8vd3d3LnczLm9yZy8yMDAwL3N2ZyI%2BPHRpdGxlPkNvZGV4PC90aXRsZT48cGF0aCBjbGlwLXJ1bGU9ImV2ZW5vZGQiIGQ9Ik04LjA4Ni40NTdhNi4xMDUgNi4xMDUgMCAwMTMuMDQ2LS40MTVjMS4zMzMuMTUzIDIuNTIxLjcyIDMuNTY0IDEuN2EuMTE3LjExNyAwIDAwLjEwNy4wMjljMS40MDgtLjM0NiAyLjc2Mi0uMjI0IDQuMDYxLjM2NmwuMDYzLjAzLjE1NC4wNzZjMS4zNTcuNzAzIDIuMzMgMS43NyAyLjkxOCAzLjE5OC4yNzguNjc5LjQxOCAxLjM4OC40MjEgMi4xMjZhNS42NTUgNS42NTUgMCAwMS0uMTggMS42MzEuMTY3LjE2NyAwIDAwLjA0LjE1NSA1Ljk4MiA1Ljk4MiAwIDAxMS41NzggMi44OTFjLjM4NSAxLjkwMS0uMDEgMy42MTUtMS4xODMgNS4xNGwtLjE4Mi4yMmE2LjA2MyA2LjA2MyAwIDAxLTIuOTM0IDEuODUxLjE2Mi4xNjIgMCAwMC0uMTA4LjEwMmMtLjI1NS43MzYtLjUxMSAxLjM2NC0uOTg3IDEuOTkyLTEuMTk5IDEuNTgyLTIuOTYyIDIuNDYyLTQuOTQ4IDIuNDUxLTEuNTgzLS4wMDgtMi45ODYtLjU4Ny00LjIxLTEuNzM2YS4xNDUuMTQ1IDAgMDAtLjE0LS4wMzJjLS41MTguMTY3LTEuMDQuMTkxLTEuNjA0LjE4NWE1LjkyNCA1LjkyNCAwIDAxLTIuNTk1LS42MjIgNi4wNTggNi4wNTggMCAwMS0yLjE0Ni0xLjc4MWMtLjIwMy0uMjY5LS40MDQtLjUyMi0uNTUxLS44MjFhNy43NCA3Ljc0IDAgMDEtLjQ5NS0xLjI4MyA2LjExIDYuMTEgMCAwMS0uMDE3LTMuMDY0LjE2Ni4xNjYgMCAwMC4wMDgtLjA3NC4xMTUuMTE1IDAgMDAtLjAzNy0uMDY0IDUuOTU4IDUuOTU4IDAgMDEtMS4zOC0yLjIwMiA1LjE5NiA1LjE5NiAwIDAxLS4zMzMtMS41ODkgNi45MTUgNi45MTUgMCAwMS4xODgtMi4xMzJjLjQ1LTEuNDg0IDEuMzA5LTIuNjQ4IDIuNTc3LTMuNDkzLjI4Mi0uMTg4LjU1LS4zMzQuODAyLS40MzguMjg2LS4xMi41NzMtLjIyLjg2MS0uMzA0YS4xMjkuMTI5IDAgMDAuMDg3LS4wODdBNi4wMTYgNi4wMTYgMCAwMTUuNjM1IDIuMzFDNi4zMTUgMS40NjQgNy4xMzIuODQ2IDguMDg2LjQ1N3ptLS44MDQgNy44NWEuODQ4Ljg0OCAwIDAwLTEuNDczLjg0MmwxLjY5NCAyLjk2NS0xLjY4OCAyLjg0OGEuODQ5Ljg0OSAwIDAwMS40Ni44NjRsMS45NC0zLjI3MmEuODQ5Ljg0OSAwIDAwLjAwNy0uODU0bC0xLjk0LTMuMzkzem01LjQ0NiA2LjI0YS44NDkuODQ5IDAgMDAwIDEuNjk1aDQuODQ4YS44NDkuODQ5IDAgMDAwLTEuNjk2aC00Ljg0OHoiPjwvcGF0aD48L3N2Zz4%3D)

Workflow 是一款图形化 Markdown 编辑器。你可以在画布上组织章节、绘制流程图，也可以在右侧直接编辑 Markdown。两边的修改会实时同步。

![同一份文档的画布和 Markdown 原文](docs/workflow.png)

## 快速开始

| 下载 | 解压后打开 | 显示 Markdown 编辑栏 |
| --- | --- | --- |
| [Windows x64](https://github.com/klrc/workflow/releases/download/v2.2.2/Workflow-2.2.2-Windows-x64.zip) | `Workflow.exe`，保留同目录下的 `workflow_markdown.dll` | `Ctrl+E` |
| [macOS · Apple 芯片和 Intel](https://github.com/klrc/workflow/releases/download/v2.2.2/Workflow-2.2.2-macOS-universal.zip) | `Workflow.app` | `⌘E` |

将 Markdown 文件拖入窗口即可打开。要在[示例文档](godot/sample.md)中试着连接两个章节，选择「文件 → 打开示例副本」。

1. 单击「卡片」展开子章节。右键选择「编辑章节」可以修改标题和正文。
2. 从「卡片」右侧的圆点拖到「连线」上，点击「完成」。
3. 打开 Markdown 编辑栏，可以看到 Mermaid 流程图里多了一行 `B --> C`。

调整卡片位置、折叠章节和缩放画布都不会改动文件。

## 从源码构建

在 macOS 上安装 Xcode 命令行工具、Godot 4.7.2 和导出模板。将 `godot` 加入 `PATH`，在仓库根目录运行以下命令。

```sh
./build.sh macOS
```

如需构建 Windows 版，再将 [LLVM-MinGW](https://github.com/mstorsjo/llvm-mingw/releases) 的 `bin` 目录加入 `PATH`。

```sh
CC=x86_64-w64-mingw32-clang ./build.sh Windows
```

构建结果位于 `.local/runs/godot/build/`。

## 许可

[MIT](LICENSE)
