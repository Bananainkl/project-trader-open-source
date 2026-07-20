import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ReactFlow,
  Background,
  Controls,
  MiniMap,
  Handle,
  Position,
  MarkerType,
  addEdge,
  useEdgesState,
  useNodesState,
  useReactFlow,
} from '@xyflow/react';
import {
  Activity,
  BarChart3,
  Cable,
  ChevronDown,
  CircleDollarSign,
  Gauge,
  GitBranch,
  Layers3,
  LineChart,
  Play,
  Plus,
  RotateCcw,
  Settings2,
  ShieldCheck,
  Sparkles,
  Target,
  Trash2,
  TrendingDown,
  TrendingUp,
  Waves,
  Zap,
} from 'lucide-react';
import { generateMarketData, getInstruments } from './data/market.js';
import { runBacktest } from './engine/backtest.js';
import { sma } from './engine/indicators.js';

const NODE_LIBRARY = {
  market: {
    label: '行情数据', category: '数据', icon: LineChart, tone: 'cyan', description: 'OHLCV 日线行情输入',
    defaults: { timeframe: '1D' },
  },
  macd: {
    label: 'MACD', category: '趋势', icon: Activity, tone: 'violet', description: '交叉与价格背离信号',
    defaults: { fast: 12, slow: 26, signal: 9, lookback: 20, condition: 'bullish_cross' },
    conditions: [['bullish_cross', '金叉'], ['bearish_cross', '死叉'], ['bullish_divergence', '底背离'], ['bearish_divergence', '顶背离']],
  },
  rsi: {
    label: 'RSI', category: '动量', icon: Gauge, tone: 'blue', description: '超买超卖与阈值穿越',
    defaults: { period: 14, threshold: 35, condition: 'cross_up' },
    conditions: [['oversold', '低于阈值'], ['overbought', '高于阈值'], ['cross_up', '向上穿越'], ['cross_down', '向下穿越']],
  },
  kdj: {
    label: 'KDJ', category: '动量', icon: Waves, tone: 'amber', description: '随机指标与交叉信号',
    defaults: { period: 9, threshold: 20, condition: 'golden_cross' },
    conditions: [['golden_cross', '金叉'], ['death_cross', '死叉'], ['oversold', 'J值超卖'], ['overbought', 'J值超买']],
  },
  volatility: {
    label: '波动率', category: '风险', icon: BarChart3, tone: 'rose', description: '年化历史波动率过滤',
    defaults: { period: 20, threshold: 32, condition: 'below' },
    conditions: [['below', '低于阈值'], ['above', '高于阈值']],
  },
  sar: {
    label: 'SAR', category: '趋势', icon: TrendingUp, tone: 'green', description: '抛物线转向信号',
    defaults: { step: 0.02, maxStep: 0.2, condition: 'bullish_flip' },
    conditions: [['bullish_flip', '多头反转'], ['bearish_flip', '空头反转'], ['above', '价格在上'], ['below', '价格在下']],
  },
  nine_turn: {
    label: '神奇九转', category: '择时', icon: Sparkles, tone: 'fuchsia', description: '九转买卖序列完成',
    defaults: { condition: 'buy_setup' },
    conditions: [['buy_setup', '买入九转'], ['sell_setup', '卖出九转']],
  },
  entry: {
    label: '进场', category: '执行', icon: Target, tone: 'green', description: '所有输入条件共振后开仓',
    defaults: { side: 'long', syncWindow: 5 },
  },
  exit: {
    label: '条件离场', category: '执行', icon: TrendingDown, tone: 'rose', description: '输入条件满足后平仓',
    defaults: {},
  },
  trailing_stop: {
    label: '移动止损', category: '风控', icon: ShieldCheck, tone: 'orange', description: '按最高/最低价格动态止损',
    defaults: { trailPct: 8, maxHolding: 80 },
  },
};

const initialNodes = [
  { id: 'market-1', type: 'market', position: { x: 30, y: 145 }, data: { params: { ...NODE_LIBRARY.market.defaults } } },
  { id: 'macd-1', type: 'macd', position: { x: 275, y: 72 }, data: { params: { ...NODE_LIBRARY.macd.defaults } } },
  { id: 'rsi-1', type: 'rsi', position: { x: 275, y: 226 }, data: { params: { ...NODE_LIBRARY.rsi.defaults } } },
  { id: 'entry-1', type: 'entry', position: { x: 530, y: 145 }, data: { params: { ...NODE_LIBRARY.entry.defaults } } },
  { id: 'stop-1', type: 'trailing_stop', position: { x: 775, y: 145 }, data: { params: { ...NODE_LIBRARY.trailing_stop.defaults } } },
];

const edgeStyle = { stroke: '#51677d', strokeWidth: 1.6 };
const initialEdges = [
  ['market-1', 'macd-1'], ['market-1', 'rsi-1'], ['macd-1', 'entry-1'], ['rsi-1', 'entry-1'], ['entry-1', 'stop-1'],
].map(([source, target], index) => ({
  id: `e-${index}`, source, target, animated: target === 'entry-1', style: edgeStyle,
  markerEnd: { type: MarkerType.ArrowClosed, color: '#657f98' },
}));

function conditionLabel(type, value) {
  return NODE_LIBRARY[type]?.conditions?.find(([key]) => key === value)?.[1] ?? '';
}

function StrategyNode({ type, data, selected }) {
  const meta = NODE_LIBRARY[type];
  const Icon = meta.icon;
  const detail = type === 'entry'
    ? (data.params.side === 'short' ? '做空' : '做多')
    : type === 'trailing_stop'
      ? `回撤 ${data.params.trailPct}%`
      : conditionLabel(type, data.params.condition) || data.params.timeframe;
  return (
    <div className={`strategy-node tone-${meta.tone} ${selected ? 'selected' : ''}`}>
      {type !== 'market' && <Handle type="target" position={Position.Left} className="node-handle" />}
      <div className="node-icon"><Icon size={17} strokeWidth={1.8} /></div>
      <div className="node-copy">
        <span>{meta.label}</span>
        <small>{detail}</small>
      </div>
      {!['exit', 'trailing_stop'].includes(type) && <Handle type="source" position={Position.Right} className="node-handle" />}
    </div>
  );
}

const nodeTypes = Object.fromEntries(Object.keys(NODE_LIBRARY).map((type) => [type, StrategyNode]));

function MetricCard({ label, value, tone = 'neutral', icon: Icon }) {
  return (
    <div className="metric-card">
      <div className={`metric-icon ${tone}`}><Icon size={15} /></div>
      <div><span>{label}</span><strong className={tone}>{value}</strong></div>
    </div>
  );
}

function EquityChart({ data }) {
  if (!data?.length) return <div className="empty-chart">运行策略后生成资金曲线</div>;
  const width = 760;
  const height = 168;
  const pad = 12;
  const values = data.map((point) => point.value);
  const min = Math.min(...values);
  const max = Math.max(...values);
  const scaleX = (index) => pad + (index / Math.max(1, data.length - 1)) * (width - pad * 2);
  const scaleY = (value) => height - pad - ((value - min) / Math.max(1, max - min)) * (height - pad * 2);
  const path = data.map((point, index) => `${index ? 'L' : 'M'} ${scaleX(index).toFixed(1)} ${scaleY(point.value).toFixed(1)}`).join(' ');
  const area = `${path} L ${width - pad} ${height - pad} L ${pad} ${height - pad} Z`;
  return (
    <svg className="equity-chart" viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none">
      <defs>
        <linearGradient id="equity-fill" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#24d39a" stopOpacity=".28" />
          <stop offset="1" stopColor="#24d39a" stopOpacity="0" />
        </linearGradient>
      </defs>
      {[0.25, 0.5, 0.75].map((value) => <line key={value} x1="0" x2={width} y1={height * value} y2={height * value} className="chart-grid" />)}
      <path d={area} fill="url(#equity-fill)" />
      <path d={path} className="equity-line" />
    </svg>
  );
}

function CandleChart({ bars, trades }) {
  const visible = bars.slice(-105);
  if (!visible.length) return null;
  const width = 920;
  const height = 235;
  const padX = 10;
  const padY = 14;
  const highs = visible.map((bar) => bar.high);
  const lows = visible.map((bar) => bar.low);
  const min = Math.min(...lows);
  const max = Math.max(...highs);
  const step = (width - padX * 2) / visible.length;
  const candleWidth = Math.max(2, step * 0.58);
  const y = (value) => padY + ((max - value) / (max - min)) * (height - padY * 2);
  const x = (index) => padX + index * step + step / 2;
  const closes = visible.map((bar) => bar.close);
  const moving = sma(closes, 20);
  const maPath = moving.map((value, index) => value == null ? null : `${index === 19 ? 'M' : 'L'} ${x(index).toFixed(1)} ${y(value).toFixed(1)}`).filter(Boolean).join(' ');
  const visibleDates = new Set(visible.map((bar) => bar.date));
  const markers = trades.flatMap((trade) => [
    visibleDates.has(trade.entryDate) ? { date: trade.entryDate, kind: 'entry', price: trade.entryPrice } : null,
    visibleDates.has(trade.exitDate) ? { date: trade.exitDate, kind: 'exit', price: trade.exitPrice } : null,
  ]).filter(Boolean);
  return (
    <svg className="candle-chart" viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none">
      {[0.2, 0.4, 0.6, 0.8].map((value) => <line key={value} x1="0" x2={width} y1={height * value} y2={height * value} className="chart-grid" />)}
      {visible.map((bar, index) => {
        const rising = bar.close >= bar.open;
        const color = rising ? '#25d49a' : '#f06678';
        const top = y(Math.max(bar.open, bar.close));
        const bodyHeight = Math.max(1.2, Math.abs(y(bar.open) - y(bar.close)));
        return (
          <g key={bar.date}>
            <line x1={x(index)} x2={x(index)} y1={y(bar.high)} y2={y(bar.low)} stroke={color} strokeWidth="1" />
            <rect x={x(index) - candleWidth / 2} y={top} width={candleWidth} height={bodyHeight} fill={color} rx=".7" />
          </g>
        );
      })}
      <path d={maPath} className="ma-line" />
      {markers.map((marker, index) => {
        const barIndex = visible.findIndex((bar) => bar.date === marker.date);
        const markerY = y(marker.price);
        return <path key={`${marker.date}-${marker.kind}-${index}`} d={marker.kind === 'entry' ? `M ${x(barIndex)} ${markerY + 10} l -5 8 h 10 z` : `M ${x(barIndex)} ${markerY - 10} l -5 -8 h 10 z`} fill={marker.kind === 'entry' ? '#43dfa9' : '#ff7182'} />;
      })}
    </svg>
  );
}

function NumberField({ label, value, onChange, step = 1, suffix }) {
  return (
    <label className="field">
      <span>{label}</span>
      <div className="input-shell">
        <input type="number" step={step} value={value} onChange={(event) => onChange(Number(event.target.value))} />
        {suffix && <em>{suffix}</em>}
      </div>
    </label>
  );
}

function Inspector({ node, onChange, onDelete }) {
  if (!node) {
    return (
      <div className="inspector-empty">
        <Cable size={28} />
        <strong>选择一个模块</strong>
        <p>点击画布中的节点，即可调整参数和触发条件。</p>
      </div>
    );
  }
  const meta = NODE_LIBRARY[node.type];
  const params = node.data.params;
  const update = (key, value) => onChange({ ...params, [key]: value });
  return (
    <div className="inspector-form">
      <div className="inspector-heading">
        <div className={`node-icon tone-${meta.tone}`}><meta.icon size={18} /></div>
        <div><span>模块设置</span><strong>{meta.label}</strong></div>
      </div>
      <p className="inspector-description">{meta.description}</p>
      {meta.conditions && (
        <label className="field">
          <span>触发条件</span>
          <div className="select-shell">
            <select value={params.condition} onChange={(event) => update('condition', event.target.value)}>
              {meta.conditions.map(([value, label]) => <option key={value} value={value}>{label}</option>)}
            </select>
            <ChevronDown size={14} />
          </div>
        </label>
      )}
      {node.type === 'macd' && <>
        <div className="field-row"><NumberField label="快线" value={params.fast} onChange={(value) => update('fast', value)} /><NumberField label="慢线" value={params.slow} onChange={(value) => update('slow', value)} /></div>
        <div className="field-row"><NumberField label="信号线" value={params.signal} onChange={(value) => update('signal', value)} /><NumberField label="背离窗口" value={params.lookback} onChange={(value) => update('lookback', value)} /></div>
      </>}
      {node.type === 'rsi' && <div className="field-row"><NumberField label="周期" value={params.period} onChange={(value) => update('period', value)} /><NumberField label="阈值" value={params.threshold} onChange={(value) => update('threshold', value)} /></div>}
      {node.type === 'kdj' && <div className="field-row"><NumberField label="周期" value={params.period} onChange={(value) => update('period', value)} /><NumberField label="阈值" value={params.threshold} onChange={(value) => update('threshold', value)} /></div>}
      {node.type === 'volatility' && <div className="field-row"><NumberField label="周期" value={params.period} onChange={(value) => update('period', value)} /><NumberField label="年化阈值" value={params.threshold} suffix="%" onChange={(value) => update('threshold', value)} /></div>}
      {node.type === 'sar' && <div className="field-row"><NumberField label="步长" value={params.step} step={0.01} onChange={(value) => update('step', value)} /><NumberField label="最大步长" value={params.maxStep} step={0.01} onChange={(value) => update('maxStep', value)} /></div>}
      {node.type === 'entry' && (
        <>
          <label className="field"><span>交易方向</span><div className="segmented"><button className={params.side === 'long' ? 'active' : ''} onClick={() => update('side', 'long')}>做多</button><button className={params.side === 'short' ? 'active' : ''} onClick={() => update('side', 'short')}>做空</button></div></label>
          <NumberField label="信号共振窗口" value={params.syncWindow} suffix="交易日" onChange={(value) => update('syncWindow', value)} />
        </>
      )}
      {node.type === 'trailing_stop' && <>
        <NumberField label="回撤止损" value={params.trailPct} suffix="%" step={0.5} onChange={(value) => update('trailPct', value)} />
        <NumberField label="最长持仓" value={params.maxHolding} suffix="交易日" onChange={(value) => update('maxHolding', value)} />
      </>}
      {!['market'].includes(node.type) && <button className="delete-button" onClick={onDelete}><Trash2 size={15} /> 删除模块</button>}
    </div>
  );
}

function pct(value) {
  return `${value >= 0 ? '+' : ''}${(value * 100).toFixed(1)}%`;
}

function money(value, currency) {
  return new Intl.NumberFormat('zh-CN', { maximumFractionDigits: 0, style: 'currency', currency }).format(value);
}

export default function App() {
  const instruments = useMemo(() => getInstruments(), []);
  const [symbol, setSymbol] = useState('600519.SH');
  const [period, setPeriod] = useState(780);
  const [nodes, setNodes, onNodesChange] = useNodesState(initialNodes);
  const [edges, setEdges, onEdgesChange] = useEdgesState(initialEdges);
  const [selectedId, setSelectedId] = useState(null);
  const [capital, setCapital] = useState(1_000_000);
  const [positionMode, setPositionMode] = useState('percent');
  const [positionValue, setPositionValue] = useState(25);
  const [commission, setCommission] = useState(0.03);
  const [slippage, setSlippage] = useState(0.05);
  const [result, setResult] = useState(null);
  const [analysisTab, setAnalysisTab] = useState('overview');
  const [runState, setRunState] = useState('ready');
  const { screenToFlowPosition, fitView } = useReactFlow();
  const bars = useMemo(() => generateMarketData(symbol, period), [symbol, period]);
  const selectedNode = nodes.find((node) => node.id === selectedId) ?? null;
  const instrument = instruments[symbol];
  const parameterSweep = useMemo(() => {
    if (!result) return [];
    return [4, 6, 8, 10, 12].map((trailPct) => {
      const scenarioNodes = nodes.map((node) => node.type === 'trailing_stop' ? { ...node, data: { ...node.data, params: { ...node.data.params, trailPct } } } : node);
      const scenario = runBacktest({ bars, nodes: scenarioNodes, edges, capital, positionMode, positionValue, commission, slippage });
      return { trailPct, ...scenario.metrics };
    });
  }, [result, nodes, bars, edges, capital, positionMode, positionValue, commission, slippage]);

  const onConnect = useCallback((connection) => setEdges((current) => addEdge({
    ...connection, animated: connection.target?.startsWith('entry'), style: edgeStyle,
    markerEnd: { type: MarkerType.ArrowClosed, color: '#657f98' },
  }, current)), [setEdges]);

  const addNode = useCallback((type, position) => {
    const id = `${type}-${Date.now()}`;
    setNodes((current) => [...current, {
      id,
      type,
      position: position ?? { x: 320 + Math.random() * 180, y: 100 + Math.random() * 220 },
      data: { params: { ...NODE_LIBRARY[type].defaults } },
    }]);
    setSelectedId(id);
  }, [setNodes]);

  const onDrop = useCallback((event) => {
    event.preventDefault();
    const type = event.dataTransfer.getData('application/strategy-node');
    if (!type) return;
    addNode(type, screenToFlowPosition({ x: event.clientX, y: event.clientY }));
  }, [addNode, screenToFlowPosition]);

  const run = useCallback(() => {
    setRunState('running');
    window.setTimeout(() => {
      setResult(runBacktest({ bars, nodes, edges, capital, positionMode, positionValue, commission, slippage }));
      setRunState('done');
    }, 220);
  }, [bars, nodes, edges, capital, positionMode, positionValue, commission, slippage]);

  useEffect(() => {
    setResult(null);
    setRunState('ready');
    setAnalysisTab('overview');
  }, [symbol, period]);

  const updateSelected = (params) => setNodes((current) => current.map((node) => node.id === selectedId ? { ...node, data: { ...node.data, params } } : node));
  const deleteSelected = () => {
    setNodes((current) => current.filter((node) => node.id !== selectedId));
    setEdges((current) => current.filter((edge) => edge.source !== selectedId && edge.target !== selectedId));
    setSelectedId(null);
  };
  const resetGraph = () => {
    setNodes(initialNodes);
    setEdges(initialEdges);
    setSelectedId(null);
    window.setTimeout(() => fitView({ padding: 0.2 }), 30);
  };

  const metrics = result?.metrics;
  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="brand"><div className="brand-mark"><GitBranch size={19} /></div><div><strong>Signal Canvas</strong><span>策略实验室</span></div></div>
        <div className="top-context">
          <div className="project-name"><span className="live-dot" />动量共振策略 <small>已保存</small></div>
          <div className="divider" />
          <label className="symbol-select">
            <select value={symbol} onChange={(event) => setSymbol(event.target.value)}>
              {Object.entries(instruments).map(([code, item]) => <option key={code} value={code}>{code} · {item.name}</option>)}
            </select><ChevronDown size={14} />
          </label>
          <label className="period-select"><select value={period} onChange={(event) => setPeriod(Number(event.target.value))}><option value={260}>近1年</option><option value={520}>近2年</option><option value={780}>近3年</option></select><ChevronDown size={14} /></label>
        </div>
        <div className="top-actions"><span className="demo-badge">DEMO 行情</span><button className="ghost-button" onClick={resetGraph}><RotateCcw size={15} />重置</button><button className="run-button" onClick={run} disabled={runState === 'running'}><Play size={16} fill="currentColor" />{runState === 'running' ? '计算中…' : '运行回测'}</button></div>
      </header>

      <main className="workspace">
        <aside className="library-panel panel">
          <div className="panel-title"><div><Layers3 size={16} /><strong>模块库</strong></div><span>{Object.keys(NODE_LIBRARY).length}</span></div>
          <p className="panel-hint">拖入画布或点击添加</p>
          {['数据', '趋势', '动量', '风险', '择时', '执行', '风控'].map((category) => (
            <section className="library-section" key={category}>
              <h3>{category}</h3>
              {Object.entries(NODE_LIBRARY).filter(([, meta]) => meta.category === category).map(([type, meta]) => {
                const Icon = meta.icon;
                return (
                  <button key={type} className={`library-item tone-${meta.tone}`} draggable onDragStart={(event) => { event.dataTransfer.setData('application/strategy-node', type); event.dataTransfer.effectAllowed = 'move'; }} onClick={() => addNode(type)}>
                    <span className="library-icon"><Icon size={16} /></span><span><strong>{meta.label}</strong><small>{meta.description}</small></span><Plus size={14} className="add-icon" />
                  </button>
                );
              })}
            </section>
          ))}
        </aside>

        <section className="center-stage">
          <div className="canvas-card panel" onDrop={onDrop} onDragOver={(event) => { event.preventDefault(); event.dataTransfer.dropEffect = 'move'; }}>
            <div className="canvas-toolbar">
              <div><span className="eyebrow">策略画布</span><strong>所有连入“进场”的指标按 AND 共振</strong></div>
              <div className="canvas-legend"><span><i className="condition-dot" />条件</span><span><i className="action-dot" />执行</span></div>
            </div>
            <ReactFlow
              nodes={nodes}
              edges={edges}
              nodeTypes={nodeTypes}
              onNodesChange={onNodesChange}
              onEdgesChange={onEdgesChange}
              onConnect={onConnect}
              onNodeClick={(_, node) => setSelectedId(node.id)}
              onPaneClick={() => setSelectedId(null)}
              fitView
              fitViewOptions={{ padding: 0.22 }}
              minZoom={0.5}
              maxZoom={1.6}
              deleteKeyCode={['Backspace', 'Delete']}
              proOptions={{ hideAttribution: true }}
            >
              <Background color="#23374a" gap={22} size={1} />
              <Controls showInteractive={false} />
              <MiniMap nodeColor={(node) => NODE_LIBRARY[node.type]?.tone === 'green' ? '#24cf96' : '#60758a'} maskColor="rgba(4, 12, 20, .72)" />
            </ReactFlow>
          </div>

          <div className="analysis-card panel">
            <div className="analysis-header">
              <div><span className="eyebrow">回测结果</span><strong>{instrument.name} · {bars[0].date} — {bars.at(-1).date}</strong></div>
              <div className="result-tabs"><button className={analysisTab === 'overview' ? 'active' : ''} onClick={() => setAnalysisTab('overview')}>总览</button><button className={analysisTab === 'trades' ? 'active' : ''} onClick={() => setAnalysisTab('trades')}>交易明细</button><button className={analysisTab === 'params' ? 'active' : ''} onClick={() => setAnalysisTab('params')}>参数分析</button></div>
            </div>
            {analysisTab === 'overview' && <>
            <div className="metric-grid">
              <MetricCard label="累计收益" value={metrics ? pct(metrics.totalReturn) : '—'} tone={metrics?.totalReturn >= 0 ? 'positive' : 'negative'} icon={TrendingUp} />
              <MetricCard label="年化收益" value={metrics ? pct(metrics.annualizedReturn) : '—'} tone={metrics?.annualizedReturn >= 0 ? 'positive' : 'negative'} icon={Zap} />
              <MetricCard label="最大回撤" value={metrics ? pct(metrics.maxDrawdown) : '—'} tone="negative" icon={TrendingDown} />
              <MetricCard label="胜率" value={metrics ? `${(metrics.winRate * 100).toFixed(1)}%` : '—'} tone="blue" icon={Target} />
              <MetricCard label="盈亏比" value={metrics ? (Number.isFinite(metrics.profitFactor) ? metrics.profitFactor.toFixed(2) : '∞') : '—'} tone="amber" icon={CircleDollarSign} />
              <MetricCard label="交易次数" value={metrics ? `${metrics.tradeCount}` : '—'} tone="neutral" icon={Activity} />
            </div>
            <div className="chart-grid-layout">
              <div className="chart-panel">
                <div className="chart-title"><div><strong>资金曲线</strong><span>初始 {money(capital, instrument.currency)}</span></div>{result && <strong>{money(result.finalCapital, instrument.currency)}</strong>}</div>
                <EquityChart data={result?.equity} />
              </div>
              <div className="chart-panel price-panel">
                <div className="chart-title"><div><strong>价格与交易信号</strong><span>最近105个交易日 · MA20</span></div><div className="marker-legend"><span className="buy-marker" />进场<span className="sell-marker" />离场</div></div>
                <CandleChart bars={bars} trades={result?.trades ?? []} />
              </div>
            </div>
            {result?.trades?.length > 0 && (
              <div className="trade-strip">
                <span>最近交易</span>
                {result.trades.slice(-4).reverse().map((trade, index) => <div key={`${trade.entryDate}-${index}`}><strong>{trade.entryDate}</strong><span>→ {trade.exitDate}</span><em className={trade.pnl >= 0 ? 'positive' : 'negative'}>{pct(trade.returnPct)}</em><small>{trade.reason}</small></div>)}
              </div>
            )}
            </>}
            {analysisTab === 'trades' && (
              <div className="table-view">
                <div className="table-summary"><div><span>完成交易</span><strong>{result?.trades.length ?? 0}</strong></div><div><span>平均单笔</span><strong className={(metrics?.avgTrade ?? 0) >= 0 ? 'positive' : 'negative'}>{metrics ? pct(metrics.avgTrade) : '—'}</strong></div><div><span>期末资金</span><strong>{result ? money(result.finalCapital, instrument.currency) : '—'}</strong></div></div>
                <div className="data-table-wrap"><table><thead><tr><th>#</th><th>方向</th><th>进场日期</th><th>进场价</th><th>离场日期</th><th>离场价</th><th>持仓</th><th>离场原因</th><th>收益率</th><th>盈亏</th></tr></thead><tbody>
                  {(result?.trades ?? []).map((trade, index) => <tr key={`${trade.entryDate}-${index}`}><td>{index + 1}</td><td>{trade.side === 'long' ? '做多' : '做空'}</td><td>{trade.entryDate}</td><td>{trade.entryPrice.toFixed(2)}</td><td>{trade.exitDate}</td><td>{trade.exitPrice.toFixed(2)}</td><td>{trade.bars}日</td><td>{trade.reason}</td><td className={trade.returnPct >= 0 ? 'positive' : 'negative'}>{pct(trade.returnPct)}</td><td className={trade.pnl >= 0 ? 'positive' : 'negative'}>{money(trade.pnl, instrument.currency)}</td></tr>)}
                  {!result?.trades?.length && <tr><td colSpan="10" className="empty-row">请先运行策略，或调整共振窗口以产生交易</td></tr>}
                </tbody></table></div>
              </div>
            )}
            {analysisTab === 'params' && (
              <div className="parameter-view">
                <div className="parameter-callout"><Settings2 size={17} /><div><strong>移动止损敏感性测试</strong><span>保持其他条件一致，分别测试不同回撤阈值。绿色标记当前表现最优的累计收益。</span></div></div>
                <div className="sweep-grid">
                  {parameterSweep.map((row) => {
                    const best = row.totalReturn === Math.max(...parameterSweep.map((item) => item.totalReturn));
                    return <div className={`sweep-card ${best ? 'best' : ''}`} key={row.trailPct}><div><span>移动止损</span><strong>{row.trailPct}%</strong></div><dl><dt>累计收益</dt><dd className={row.totalReturn >= 0 ? 'positive' : 'negative'}>{pct(row.totalReturn)}</dd><dt>胜率</dt><dd>{(row.winRate * 100).toFixed(1)}%</dd><dt>最大回撤</dt><dd className="negative">{pct(row.maxDrawdown)}</dd><dt>交易次数</dt><dd>{row.tradeCount}</dd></dl>{best && <em>本组最优</em>}</div>;
                  })}
                </div>
              </div>
            )}
          </div>
        </section>

        <aside className="settings-panel panel">
          <div className="panel-title"><div><Settings2 size={16} /><strong>属性与资金</strong></div></div>
          <div className="settings-scroll">
            <Inspector node={selectedNode} onChange={updateSelected} onDelete={deleteSelected} />
            <div className="settings-divider" />
            <section className="capital-section">
              <div className="section-heading"><CircleDollarSign size={16} /><div><strong>资金设置</strong><span>决定每笔交易的实际规模</span></div></div>
              <NumberField label={`初始资金 · ${instrument.currency}`} value={capital} step={10000} onChange={setCapital} />
              <label className="field"><span>仓位方式</span><div className="segmented"><button className={positionMode === 'percent' ? 'active' : ''} onClick={() => { setPositionMode('percent'); setPositionValue(25); }}>权益比例</button><button className={positionMode === 'fixed' ? 'active' : ''} onClick={() => { setPositionMode('fixed'); setPositionValue(Math.round(capital * 0.2)); }}>固定金额</button></div></label>
              <NumberField label={positionMode === 'percent' ? '单次仓位' : '单次投入'} value={positionValue} step={positionMode === 'percent' ? 5 : 10000} suffix={positionMode === 'percent' ? '%' : instrument.currency} onChange={setPositionValue} />
              <div className="field-row"><NumberField label="佣金" value={commission} step={0.01} suffix="%" onChange={setCommission} /><NumberField label="滑点" value={slippage} step={0.01} suffix="%" onChange={setSlippage} /></div>
              <div className="cost-note"><ShieldCheck size={14} /><span>回测已计入双边佣金和滑点，不包含税费与汇率波动。</span></div>
            </section>
          </div>
          <button className="run-button bottom-run" onClick={run} disabled={runState === 'running'}><Play size={16} fill="currentColor" />{runState === 'running' ? '正在回测…' : '一键运行策略'}</button>
        </aside>
      </main>
    </div>
  );
}
