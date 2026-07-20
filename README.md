# Signal Canvas

一个不依赖 AI 的图形化交易策略原型。用户通过拖放指标模块、连接条件节点和设置资金参数，完成策略搭建、回测及参数敏感性分析。仓库同时包含原生 macOS 26 SwiftUI 应用和 Web 原型。

## 已实现

- 节点式策略画布：拖放、连线、删除、缩放和小地图
- 指标模块：MACD、RSI、KDJ、历史波动率、SAR、神奇九转
- 执行模块：做多/做空进场、条件离场、移动止损
- 指标共振：所有连入进场节点的信号按 AND 组合，支持 0～N 个交易日的共振窗口
- 资金模型：初始资金、固定金额/权益比例、佣金、滑点
- 回测结果：累计收益、年化收益、最大回撤、胜率、盈亏比、交易次数
- 可视化：资金曲线、K线、MA20、进出场标记
- 交易明细：逐笔进出场、持仓时间、离场原因和盈亏
- 参数分析：移动止损阈值敏感性比较
- 多市场演示标的：A股、美股、港股、日股、韩股

> 当前行情是确定性生成的 DEMO 数据，用于验证产品交互和回测链路，不代表真实证券行情。

## 原生 macOS 26 应用

要求 Xcode 26 和 macOS 26 SDK。项目使用 XcodeGen 生成：

```bash
xcodegen generate
xcodebuild -project SignalCanvas.xcodeproj \
  -scheme SignalCanvas \
  -configuration Debug \
  -derivedDataPath .build-macos \
  CODE_SIGNING_ALLOWED=NO build
open ".build-macos/Build/Products/Debug/Signal Canvas.app"
```

原生代码位于 `macos/SignalCanvas/`，包含 SwiftUI 节点画布、指标计算、回测引擎、交易明细和参数敏感性分析。

## Web 原型

```bash
npm install
npm run dev
```

打开 `http://localhost:5173`。

生产构建：

```bash
npm run build
npm run preview
```

## 代码结构

```text
src/
├── App.jsx                 # 策略画布、参数面板和结果视图
├── data/market.js          # 演示行情与证券元数据
├── engine/indicators.js    # 确定性指标计算
├── engine/backtest.js      # 策略编译、执行和绩效计算
└── styles.css              # 产品界面样式
macos/SignalCanvas/
├── SignalCanvasApp.swift   # 应用入口、菜单与键盘快捷键
├── StrategyCanvasView.swift # 原生节点画布与连线交互
├── MarketEngine.swift      # Swift 指标及回测引擎
└── BacktestDashboardView.swift # 图表、指标和交易明细
```

## 接入真实行情时的替换点

保持指标和回测引擎不变，将 `src/data/market.js` 替换为后端统一行情接口。建议后端返回标准 OHLCV：

```json
{
  "symbol": "AAPL",
  "market": "US",
  "currency": "USD",
  "timezone": "America/New_York",
  "adjustment": "forward",
  "bars": [
    {
      "date": "2026-07-17",
      "open": 210.1,
      "high": 214.3,
      "low": 209.7,
      "close": 213.8,
      "volume": 50200000
    }
  ]
}
```

进入生产前还需要补充：真实行情服务、交易日历、复权和公司行为、策略持久化、用户系统、后端任务队列、回测单元测试以及数据授权审查。

## 仓库说明

本仓库只保存源码和项目配置。`node_modules`、Web 构建产物、Xcode Derived Data、测试截图和发布压缩包不进入 Git。

当前项目是原型，不构成投资建议，演示数据也不可用于真实交易决策。

## 许可证

项目以 [MIT License](LICENSE) 开源。第三方依赖仍遵循各自的许可证。
