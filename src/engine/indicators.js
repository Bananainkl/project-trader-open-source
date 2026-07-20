function finite(value, fallback = null) {
  return Number.isFinite(value) ? value : fallback;
}

export function sma(values, period) {
  const out = Array(values.length).fill(null);
  let sum = 0;
  for (let i = 0; i < values.length; i += 1) {
    sum += values[i];
    if (i >= period) sum -= values[i - period];
    if (i >= period - 1) out[i] = sum / period;
  }
  return out;
}

export function ema(values, period) {
  const out = Array(values.length).fill(null);
  if (!values.length) return out;
  const alpha = 2 / (period + 1);
  out[0] = values[0];
  for (let i = 1; i < values.length; i += 1) out[i] = alpha * values[i] + (1 - alpha) * out[i - 1];
  return out;
}

export function macd(values, fast = 12, slow = 26, signal = 9) {
  const fastLine = ema(values, fast);
  const slowLine = ema(values, slow);
  const line = values.map((_, i) => fastLine[i] - slowLine[i]);
  const signalLine = ema(line, signal);
  return { line, signal: signalLine, histogram: line.map((value, i) => value - signalLine[i]) };
}

export function rsi(values, period = 14) {
  const out = Array(values.length).fill(null);
  if (values.length <= period) return out;
  let gains = 0;
  let losses = 0;
  for (let i = 1; i <= period; i += 1) {
    const delta = values[i] - values[i - 1];
    gains += Math.max(delta, 0);
    losses += Math.max(-delta, 0);
  }
  let avgGain = gains / period;
  let avgLoss = losses / period;
  out[period] = avgLoss === 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss);
  for (let i = period + 1; i < values.length; i += 1) {
    const delta = values[i] - values[i - 1];
    avgGain = (avgGain * (period - 1) + Math.max(delta, 0)) / period;
    avgLoss = (avgLoss * (period - 1) + Math.max(-delta, 0)) / period;
    out[i] = avgLoss === 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss);
  }
  return out;
}

export function kdj(bars, period = 9, smoothK = 3, smoothD = 3) {
  const k = Array(bars.length).fill(null);
  const d = Array(bars.length).fill(null);
  const j = Array(bars.length).fill(null);
  let previousK = 50;
  let previousD = 50;
  for (let i = period - 1; i < bars.length; i += 1) {
    const window = bars.slice(i - period + 1, i + 1);
    const highest = Math.max(...window.map((bar) => bar.high));
    const lowest = Math.min(...window.map((bar) => bar.low));
    const rsv = highest === lowest ? 50 : ((bars[i].close - lowest) / (highest - lowest)) * 100;
    previousK = ((smoothK - 1) * previousK + rsv) / smoothK;
    previousD = ((smoothD - 1) * previousD + previousK) / smoothD;
    k[i] = previousK;
    d[i] = previousD;
    j[i] = 3 * previousK - 2 * previousD;
  }
  return { k, d, j };
}

export function atr(bars, period = 14) {
  const ranges = bars.map((bar, i) => {
    if (i === 0) return bar.high - bar.low;
    return Math.max(bar.high - bar.low, Math.abs(bar.high - bars[i - 1].close), Math.abs(bar.low - bars[i - 1].close));
  });
  return ema(ranges, period);
}

export function volatility(values, period = 20) {
  const returns = values.map((value, i) => (i === 0 ? 0 : Math.log(value / values[i - 1])));
  const out = Array(values.length).fill(null);
  for (let i = period; i < values.length; i += 1) {
    const window = returns.slice(i - period + 1, i + 1);
    const mean = window.reduce((sum, value) => sum + value, 0) / period;
    const variance = window.reduce((sum, value) => sum + (value - mean) ** 2, 0) / (period - 1);
    out[i] = Math.sqrt(variance) * Math.sqrt(252) * 100;
  }
  return out;
}

export function parabolicSar(bars, step = 0.02, maxStep = 0.2) {
  const out = Array(bars.length).fill(null);
  if (bars.length < 2) return out;
  let uptrend = bars[1].close >= bars[0].close;
  let extreme = uptrend ? bars[0].high : bars[0].low;
  let sar = uptrend ? bars[0].low : bars[0].high;
  let acceleration = step;
  out[0] = sar;
  for (let i = 1; i < bars.length; i += 1) {
    sar += acceleration * (extreme - sar);
    if (uptrend) {
      sar = Math.min(sar, bars[i - 1].low, i > 1 ? bars[i - 2].low : bars[i - 1].low);
      if (bars[i].low < sar) {
        uptrend = false;
        sar = extreme;
        extreme = bars[i].low;
        acceleration = step;
      } else if (bars[i].high > extreme) {
        extreme = bars[i].high;
        acceleration = Math.min(maxStep, acceleration + step);
      }
    } else {
      sar = Math.max(sar, bars[i - 1].high, i > 1 ? bars[i - 2].high : bars[i - 1].high);
      if (bars[i].high > sar) {
        uptrend = true;
        sar = extreme;
        extreme = bars[i].high;
        acceleration = step;
      } else if (bars[i].low < extreme) {
        extreme = bars[i].low;
        acceleration = Math.min(maxStep, acceleration + step);
      }
    }
    out[i] = sar;
  }
  return out;
}

export function nineTurn(values) {
  const buy = Array(values.length).fill(false);
  const sell = Array(values.length).fill(false);
  for (let i = 12; i < values.length; i += 1) {
    let buyCount = 0;
    let sellCount = 0;
    for (let offset = 0; offset < 9; offset += 1) {
      const index = i - offset;
      if (values[index] < values[index - 4]) buyCount += 1;
      if (values[index] > values[index - 4]) sellCount += 1;
    }
    buy[i] = buyCount === 9;
    sell[i] = sellCount === 9;
  }
  return { buy, sell };
}

export function evaluateIndicator(type, params, bars) {
  const closes = bars.map((bar) => bar.close);
  const signal = Array(bars.length).fill(false);
  let values = Array(bars.length).fill(null);

  if (type === 'macd') {
    const result = macd(closes, params.fast, params.slow, params.signal);
    values = result.histogram;
    for (let i = Math.max(params.slow, params.lookback ?? 20); i < bars.length; i += 1) {
      if (params.condition === 'bullish_cross') signal[i] = result.line[i] > result.signal[i] && result.line[i - 1] <= result.signal[i - 1];
      if (params.condition === 'bearish_cross') signal[i] = result.line[i] < result.signal[i] && result.line[i - 1] >= result.signal[i - 1];
      const lookback = params.lookback ?? 20;
      if (params.condition === 'bullish_divergence') signal[i] = closes[i] < Math.min(...closes.slice(i - lookback, i - 2)) && result.histogram[i] > Math.min(...result.histogram.slice(i - lookback, i - 2));
      if (params.condition === 'bearish_divergence') signal[i] = closes[i] > Math.max(...closes.slice(i - lookback, i - 2)) && result.histogram[i] < Math.max(...result.histogram.slice(i - lookback, i - 2));
    }
  }

  if (type === 'rsi') {
    values = rsi(closes, params.period);
    for (let i = params.period + 1; i < bars.length; i += 1) {
      if (params.condition === 'oversold') signal[i] = values[i] <= params.threshold;
      if (params.condition === 'overbought') signal[i] = values[i] >= params.threshold;
      if (params.condition === 'cross_up') signal[i] = values[i] > params.threshold && values[i - 1] <= params.threshold;
      if (params.condition === 'cross_down') signal[i] = values[i] < params.threshold && values[i - 1] >= params.threshold;
    }
  }

  if (type === 'kdj') {
    const result = kdj(bars, params.period, 3, 3);
    values = result.k;
    for (let i = params.period + 1; i < bars.length; i += 1) {
      if (params.condition === 'golden_cross') signal[i] = result.k[i] > result.d[i] && result.k[i - 1] <= result.d[i - 1];
      if (params.condition === 'death_cross') signal[i] = result.k[i] < result.d[i] && result.k[i - 1] >= result.d[i - 1];
      if (params.condition === 'oversold') signal[i] = result.j[i] <= params.threshold;
      if (params.condition === 'overbought') signal[i] = result.j[i] >= params.threshold;
    }
  }

  if (type === 'volatility') {
    values = volatility(closes, params.period);
    values.forEach((value, i) => {
      if (value == null) return;
      signal[i] = params.condition === 'below' ? value <= params.threshold : value >= params.threshold;
    });
  }

  if (type === 'sar') {
    values = parabolicSar(bars, params.step, params.maxStep);
    for (let i = 2; i < bars.length; i += 1) {
      if (params.condition === 'bullish_flip') signal[i] = closes[i] > values[i] && closes[i - 1] <= values[i - 1];
      if (params.condition === 'bearish_flip') signal[i] = closes[i] < values[i] && closes[i - 1] >= values[i - 1];
      if (params.condition === 'above') signal[i] = closes[i] > values[i];
      if (params.condition === 'below') signal[i] = closes[i] < values[i];
    }
  }

  if (type === 'nine_turn') {
    const result = nineTurn(closes);
    values = closes.map((_, i) => (result.buy[i] ? -9 : result.sell[i] ? 9 : null));
    return { signal: params.condition === 'buy_setup' ? result.buy : result.sell, values };
  }

  return { signal, values: values.map((value) => finite(value)) };
}
