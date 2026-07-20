const instruments = {
  '600519.SH': { name: '贵州茅台', market: 'A股', currency: 'CNY', seed: 600519, start: 1360, drift: 0.00018, volatility: 0.018 },
  AAPL: { name: 'Apple', market: '美股', currency: 'USD', seed: 41234, start: 148, drift: 0.00035, volatility: 0.019 },
  '00700.HK': { name: '腾讯控股', market: '港股', currency: 'HKD', seed: 700, start: 345, drift: 0.00012, volatility: 0.022 },
  '7203.T': { name: 'Toyota', market: '日股', currency: 'JPY', seed: 7203, start: 2280, drift: 0.0002, volatility: 0.017 },
  '005930.KS': { name: '三星电子', market: '韩股', currency: 'KRW', seed: 5930, start: 68400, drift: 0.00008, volatility: 0.021 },
};

function mulberry32(seed) {
  return function random() {
    let t = (seed += 0x6d2b79f5);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function normal(random) {
  const u = Math.max(random(), 1e-9);
  const v = random();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v);
}

function tradingDates(count) {
  const dates = [];
  const cursor = new Date('2026-07-17T00:00:00Z');
  while (dates.length < count) {
    const day = cursor.getUTCDay();
    if (day !== 0 && day !== 6) dates.unshift(cursor.toISOString().slice(0, 10));
    cursor.setUTCDate(cursor.getUTCDate() - 1);
  }
  return dates;
}

export function generateMarketData(symbol, count = 780) {
  const instrument = instruments[symbol] ?? instruments.AAPL;
  const random = mulberry32(instrument.seed);
  const dates = tradingDates(count);
  let previous = instrument.start;

  return dates.map((date, index) => {
    const regime = Math.sin(index / 63) * 0.0008 + Math.sin(index / 151) * 0.0005;
    const shock = normal(random) * instrument.volatility;
    const gap = normal(random) * instrument.volatility * 0.22;
    const open = previous * (1 + gap);
    const close = Math.max(0.01, previous * Math.exp(instrument.drift + regime + shock));
    const spread = Math.abs(normal(random)) * instrument.volatility * 0.65 + 0.003;
    const high = Math.max(open, close) * (1 + spread);
    const low = Math.min(open, close) * (1 - spread * 0.9);
    const volumeBase = symbol === '005930.KS' ? 12_000_000 : symbol === '600519.SH' ? 3_200_000 : 8_000_000;
    const volume = Math.round(volumeBase * (0.45 + random() * 1.4) * (1 + Math.abs(shock) * 9));
    previous = close;
    return { date, open, high, low, close, volume };
  });
}

export function getInstruments() {
  return instruments;
}
