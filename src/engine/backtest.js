import { evaluateIndicator } from './indicators.js';

function ancestorsOf(nodeId, edges, nodes) {
  const found = new Set();
  const visit = (id) => {
    edges.filter((edge) => edge.target === id).forEach((edge) => {
      if (!found.has(edge.source)) {
        found.add(edge.source);
        visit(edge.source);
      }
    });
  };
  visit(nodeId);
  return nodes.filter((node) => found.has(node.id));
}

function conjunction(seriesList, length, window = 0) {
  if (!seriesList.length) return Array(length).fill(false);
  return Array.from({ length }, (_, index) => seriesList.every((series) => {
    const start = Math.max(0, index - window);
    return series.slice(start, index + 1).some(Boolean);
  }));
}

function maxDrawdown(equity) {
  let peak = -Infinity;
  let drawdown = 0;
  equity.forEach((point) => {
    peak = Math.max(peak, point.value);
    drawdown = Math.min(drawdown, point.value / peak - 1);
  });
  return drawdown;
}

export function runBacktest({ bars, nodes, edges, capital, positionMode, positionValue, commission, slippage }) {
  const entryNode = nodes.find((node) => node.type === 'entry');
  const exitNode = nodes.find((node) => node.type === 'exit');
  const stopNode = nodes.find((node) => node.type === 'trailing_stop');
  const evaluable = new Set(['macd', 'rsi', 'kdj', 'volatility', 'sar', 'nine_turn']);
  const cache = new Map();

  const evaluateNodes = (candidateNodes) => candidateNodes
    .filter((node) => evaluable.has(node.type))
    .map((node) => {
      if (!cache.has(node.id)) cache.set(node.id, evaluateIndicator(node.type, node.data.params, bars));
      return cache.get(node.id).signal;
    });

  const entryAncestors = entryNode ? ancestorsOf(entryNode.id, edges, nodes) : [];
  const exitAncestors = exitNode ? ancestorsOf(exitNode.id, edges, nodes) : [];
  const entrySignals = conjunction(evaluateNodes(entryAncestors), bars.length, entryNode?.data?.params?.syncWindow ?? 0);
  const exitSignals = conjunction(evaluateNodes(exitAncestors), bars.length);
  const side = entryNode?.data?.params?.side ?? 'long';
  const trailPct = (stopNode?.data?.params?.trailPct ?? 8) / 100;
  const maxHolding = stopNode?.data?.params?.maxHolding ?? 80;
  const commissionRate = commission / 100;
  const slippageRate = slippage / 100;
  let cash = capital;
  let position = null;
  const trades = [];
  const equity = [];

  for (let i = 1; i < bars.length; i += 1) {
    const bar = bars[i];
    if (!position && entrySignals[i]) {
      const budget = Math.min(cash, positionMode === 'percent' ? cash * (positionValue / 100) : positionValue);
      if (budget > 0) {
        const entryPrice = bar.open * (1 + (side === 'long' ? slippageRate : -slippageRate));
        const quantity = budget / entryPrice;
        const fee = budget * commissionRate;
        cash -= budget + fee;
        position = { side, entryIndex: i, entryDate: bar.date, entryPrice, quantity, budget, peak: entryPrice, trough: entryPrice, fee };
      }
    }

    if (position) {
      position.peak = Math.max(position.peak, bar.high);
      position.trough = Math.min(position.trough, bar.low);
      const held = i - position.entryIndex;
      const longStop = bar.low <= position.peak * (1 - trailPct);
      const shortStop = bar.high >= position.trough * (1 + trailPct);
      const graphExit = exitNode && exitAncestors.length > 0 && exitSignals[i];
      const shouldExit = graphExit || held >= maxHolding || (position.side === 'long' ? longStop : shortStop);
      if (shouldExit) {
        const reason = graphExit ? '条件离场' : held >= maxHolding ? '到期离场' : '移动止损';
        const stopPrice = position.side === 'long' ? position.peak * (1 - trailPct) : position.trough * (1 + trailPct);
        const rawExit = reason === '移动止损' ? stopPrice : bar.close;
        const exitPrice = rawExit * (1 + (position.side === 'long' ? -slippageRate : slippageRate));
        const direction = position.side === 'long' ? 1 : -1;
        const grossValue = position.budget + (exitPrice - position.entryPrice) * position.quantity * direction;
        const exitFee = Math.max(0, grossValue) * commissionRate;
        const pnl = grossValue - position.budget - position.fee - exitFee;
        cash += grossValue - exitFee;
        trades.push({ ...position, exitDate: bar.date, exitPrice, pnl, returnPct: pnl / position.budget, reason, bars: held });
        position = null;
      }
    }

    let marked = cash;
    if (position) {
      const direction = position.side === 'long' ? 1 : -1;
      marked += position.budget + (bar.close - position.entryPrice) * position.quantity * direction;
    }
    equity.push({ date: bar.date, value: marked });
  }

  if (position) {
    const bar = bars[bars.length - 1];
    const direction = position.side === 'long' ? 1 : -1;
    const grossValue = position.budget + (bar.close - position.entryPrice) * position.quantity * direction;
    const exitFee = grossValue * commissionRate;
    const pnl = grossValue - position.budget - position.fee - exitFee;
    cash += grossValue - exitFee;
    trades.push({ ...position, exitDate: bar.date, exitPrice: bar.close, pnl, returnPct: pnl / position.budget, reason: '回测结束', bars: bars.length - 1 - position.entryIndex });
  }

  const wins = trades.filter((trade) => trade.pnl > 0);
  const losses = trades.filter((trade) => trade.pnl < 0);
  const grossProfit = wins.reduce((sum, trade) => sum + trade.pnl, 0);
  const grossLoss = Math.abs(losses.reduce((sum, trade) => sum + trade.pnl, 0));
  const years = Math.max(1 / 252, bars.length / 252);
  const totalReturn = cash / capital - 1;
  return {
    trades,
    equity,
    indicatorCache: cache,
    entrySignals,
    finalCapital: cash,
    metrics: {
      totalReturn,
      annualizedReturn: (cash / capital) ** (1 / years) - 1,
      maxDrawdown: maxDrawdown(equity),
      winRate: trades.length ? wins.length / trades.length : 0,
      profitFactor: grossLoss > 0 ? grossProfit / grossLoss : grossProfit > 0 ? Infinity : 0,
      tradeCount: trades.length,
      avgTrade: trades.length ? trades.reduce((sum, trade) => sum + trade.returnPct, 0) / trades.length : 0,
    },
  };
}
