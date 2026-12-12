# Nerina

[打开在线水族箱](https://catsjuice.github.io/Nerina/) · [macOS 桌面版说明](apps/macos/README.md)

Nerina 是一只可旋转的 16:9 玻璃水族箱。Web 版使用 Three.js 与 WebGL 2，桌面壁纸使用 Swift 和 Metal。两端共用鱼体、灯具、布景的原始模型与场景配置。16 种鱼的摆尾、转向、滑行和避让都在本机实时计算。

[![Nerina 雨夜窗边水族箱](apps/web/assets/poster.webp)](https://catsjuice.github.io/Nerina/)

## 在浏览器里体验

选择雨林沉木、青龙石景、珊瑚礁缸或暮光斗鱼。拖动旋转，滚轮或双指捏合缩放。双击切换正视和预设角度，空格暂停，F 进入或退出全屏。全屏观赏时控件自动隐藏。

- 在「调节」中更换房间、水色和光线，或调整各鱼种的数量、体型、速度和游层。
- 在「视角」中切换画质、选择帧率上限、从空缸开始或导出场景 JSON。用 Mac 版的「载入」打开导出的文件，可以接着摆放沉木、水草、石头和灯具。
- 网页使用预先导出的造景与灯位，提供灯光颜色、开关、强度和光锥角度调节。自由摆件、灯具移位、多屏桌面壁纸和逐灯阴影由 macOS 版提供。
- 浏览器将设置保存在本地。页面不可见时停止绘制。建议使用支持 WebGL 2 和 DecompressionStream 的现代浏览器，并启用硬件加速。

## 本地运行

仓库已包含静态网页、压缩资源和 [Three.js r180](apps/web/vendor/THREE-LICENSE.txt)，运行网页无需下载 npm 依赖。用 Python 3 从根目录启动本地服务器。

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory apps/web
```

在浏览器访问 [本机预览](http://127.0.0.1:4173/)。如果已安装 Node.js，也可运行 `npm run dev`。通过 HTTP 提供资源，直接打开 HTML 文件会受到浏览器的本地文件访问限制。

macOS 14 或更新版本安装 Xcode 或 Command Line Tools 后可以直接构建桌面应用。

```sh
./build.sh
open build/Nerina.app
```

## 项目布局

| 目录 | 内容 |
| --- | --- |
| `apps/macos` | SwiftUI 编辑器、桌面窗口、Metal 管线、原生测试与演示导出 |
| `apps/web` | GitHub Pages 静态站点，含 JavaScript、GLSL、压缩模型和本地依赖 |
| `shared/Core` | 玻璃缸尺寸、鱼体截面、灯具、造景、场景配置与鱼群模拟的 Swift 实现 |
| `shared/Rooms` | [三幅室内背景与生成说明](shared/Rooms/README.md) |
| `tools` | 将共享模型导出为 Web 资源，校验网格、镜头与游动 |
| `Gallery` | 桌面版实机截图，演示视频可在本地另行导出 |

## 修改与校验

更改 Swift 模型、灯具、布景或预设后，在装有 Swift 和 `cwebp` 的机器上运行 `./tools/export-web.sh`。工具将材质参数与顶点分量按半精度浮点分列存储，对三角形索引做差分，再以 gzip 压缩。浏览器只下载所选缸景，按鱼种批量绘制。游动逻辑和着色器在两端分别实现，修改时请同时核对 `apps/web/src`。

```sh
node tools/check-web.mjs
npm run test:mac
```

Web 自检需要 Node 22，覆盖压缩包、五套场景、手机与桌面的 16:9 正视投影、暂停恢复和 256 条鱼模拟。原生测试需 macOS。[Pages 工作流](.github/workflows/pages.yml) 在主分支的网页相关文件更新时运行校验，只部署 `apps/web`。
