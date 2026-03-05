import { useMemo, useState } from 'react';

import hookAbi from '@shared/abis/LiquidityOptimizationHook.json';
import executorAbi from '@shared/abis/RebalanceExecutor.json';
import strategyAbi from '@shared/abis/StrategyManager.json';
import { CALLBACK_PROXY_BY_CHAIN, CHAIN_LABELS, DEFAULT_CONFIG } from '@shared/constants/protocol';
import type { RangePoint, Regime, StrategyEvent } from '@shared/types/dashboard';

type DashboardConfig = {
  lowVolThreshold: number;
  highVolThreshold: number;
  lowWidth: number;
  midWidth: number;
  highWidth: number;
  cooldownSeconds: number;
  minTickMove: number;
};

const now = () => Date.now();

export function App() {
  const [wallet, setWallet] = useState<string>('');
  const [chainId, setChainId] = useState<number>(11155111);
  const [tick, setTick] = useState<number>(-420);
  const [volatility, setVolatility] = useState<number>(18);
  const [regime, setRegime] = useState<Regime>('MID');
  const [nonce, setNonce] = useState<number>(0);
  const [safetyAck, setSafetyAck] = useState<boolean>(false);
  const [config, setConfig] = useState<DashboardConfig>(DEFAULT_CONFIG);

  const [events, setEvents] = useState<StrategyEvent[]>([]);
  const [ranges, setRanges] = useState<RangePoint[]>([
    { lowerTick: -720, upperTick: -120, centerTick: -420, timestamp: now() }
  ]);

  const activeRange = ranges[ranges.length - 1];

  const abiStats = useMemo(
    () => ({
      hookItems: hookAbi.length,
      executorItems: executorAbi.length,
      strategyItems: strategyAbi.length
    }),
    []
  );

  const callbackProxy = CALLBACK_PROXY_BY_CHAIN[chainId];

  async function connectWallet() {
    if (!window.ethereum) return;
    const accounts = (await window.ethereum.request({ method: 'eth_requestAccounts' })) as string[];
    setWallet(accounts[0] ?? '');
  }

  async function switchToSepolia() {
    if (!window.ethereum) return;
    await window.ethereum.request({
      method: 'wallet_switchEthereumChain',
      params: [{ chainId: '0xaa36a7' }]
    });
    setChainId(11155111);
  }

  function pushEvent(event: StrategyEvent) {
    setEvents((prev) => [event, ...prev].slice(0, 24));
  }

  function classifyRegime(metric: number): Regime {
    if (metric <= config.lowVolThreshold) return 'LOW';
    if (metric >= config.highVolThreshold) return 'HIGH';
    return 'MID';
  }

  function pickWidth(nextRegime: Regime): number {
    if (nextRegime === 'LOW') return config.lowWidth;
    if (nextRegime === 'HIGH') return config.highWidth;
    return config.midWidth;
  }

  function simulateSwap() {
    const delta = Math.floor(Math.random() * 220) - 110;
    const nextTick = tick + delta;
    const nextVol = Math.max(1, Math.floor((volatility * 7 + Math.abs(delta)) / 8));

    setTick(nextTick);
    setVolatility(nextVol);

    pushEvent({
      id: `swap-${now()}`,
      stage: 'swap',
      summary: `Swap moved tick by ${delta}`,
      timestamp: now(),
      payload: { tick: nextTick, delta, volumeProxy: Math.abs(delta) * 1_000 }
    });

    pushEvent({
      id: `telemetry-${now()}`,
      stage: 'telemetry',
      summary: 'Hook emitted telemetry',
      timestamp: now(),
      payload: { ewmaAbsTickDelta: nextVol, lpFeeBps: 30 }
    });
  }

  function simulateDecision() {
    const nextRegime = classifyRegime(volatility);
    const width = pickWidth(nextRegime);
    const lower = tick - width;
    const upper = tick + width;

    setRegime(nextRegime);

    pushEvent({
      id: `decision-${now()}`,
      stage: 'decision',
      summary: `Reactive classified regime as ${nextRegime}`,
      timestamp: now(),
      payload: { lowerTick: lower, upperTick: upper, nonce: nonce + 1 }
    });
  }

  function simulateCallbackAndRebalance() {
    if (!safetyAck) return;

    const nextRegime = classifyRegime(volatility);
    const width = pickWidth(nextRegime);
    const lower = tick - width;
    const upper = tick + width;
    const nextNonce = nonce + 1;

    setNonce(nextNonce);
    setRegime(nextRegime);
    setRanges((prev) => [...prev, { lowerTick: lower, upperTick: upper, centerTick: tick, timestamp: now() }]);

    pushEvent({
      id: `callback-${now()}`,
      stage: 'callback',
      summary: 'Reactive emitted callback payload',
      timestamp: now(),
      payload: { callbackProxy: callbackProxy ?? 'n/a', nonce: nextNonce }
    });

    pushEvent({
      id: `rebalance-${now()}`,
      stage: 'rebalance',
      summary: 'Executor applied strategy rebalance',
      timestamp: now(),
      payload: { lowerTick: lower, upperTick: upper, regime: nextRegime }
    });
  }

  return (
    <div className="page">
      <header className="hero">
        <div>
          <p className="eyebrow">Autonomous Liquidity Optimization Hook</p>
          <h1>Institutional LP Control Room</h1>
          <p className="subcopy">
            Deterministic volatility-adaptive ranges with Reactive callback execution and Uniswap v4 hook telemetry.
          </p>
        </div>
        <div className="walletBox">
          <p>{wallet ? `Wallet: ${wallet.slice(0, 6)}...${wallet.slice(-4)}` : 'Wallet not connected'}</p>
          <p>Network: {CHAIN_LABELS[chainId] ?? `Chain ${chainId}`}</p>
          <div className="walletButtons">
            <button onClick={connectWallet}>Connect Wallet</button>
            <button onClick={switchToSepolia}>Switch Sepolia</button>
          </div>
        </div>
      </header>

      <section className="metrics">
        <article>
          <h3>Current Tick</h3>
          <p>{tick}</p>
        </article>
        <article>
          <h3>Volatility Proxy</h3>
          <p>{volatility}</p>
        </article>
        <article>
          <h3>Regime</h3>
          <p>{regime}</p>
        </article>
        <article>
          <h3>Nonce</h3>
          <p>{nonce}</p>
        </article>
      </section>

      <section className="layout">
        <article className="card rangeCard">
          <h2>Range Visualizer</h2>
          <svg viewBox="0 0 1000 180" className="rangeViz" role="img" aria-label="Active LP range">
            <line x1="0" y1="90" x2="1000" y2="90" className="axis" />
            <rect
              x={Math.max(0, 500 + activeRange.lowerTick / 4)}
              y={50}
              width={Math.max(12, (activeRange.upperTick - activeRange.lowerTick) / 4)}
              height={80}
              className="rangeBand"
            />
            <line x1="500" y1="30" x2="500" y2="150" className="currentTick" />
          </svg>
          <p>
            Active range: <strong>{activeRange.lowerTick}</strong> to <strong>{activeRange.upperTick}</strong>
          </p>
          <div className="actions">
            <button onClick={simulateSwap}>1. Simulate Swap</button>
            <button onClick={simulateDecision}>2. Evaluate Strategy</button>
            <button onClick={simulateCallbackAndRebalance}>3. Execute Callback Rebalance</button>
          </div>
        </article>

        <article className="card">
          <h2>Strategy Controls</h2>
          <label>
            Low Vol Threshold
            <input
              type="number"
              value={config.lowVolThreshold}
              onChange={(e) => setConfig({ ...config, lowVolThreshold: Number(e.target.value) })}
            />
          </label>
          <label>
            High Vol Threshold
            <input
              type="number"
              value={config.highVolThreshold}
              onChange={(e) => setConfig({ ...config, highVolThreshold: Number(e.target.value) })}
            />
          </label>
          <label>
            Cooldown Seconds
            <input
              type="number"
              value={config.cooldownSeconds}
              onChange={(e) => setConfig({ ...config, cooldownSeconds: Number(e.target.value) })}
            />
          </label>
          <label>
            Minimum Tick Move
            <input
              type="number"
              value={config.minTickMove}
              onChange={(e) => setConfig({ ...config, minTickMove: Number(e.target.value) })}
            />
          </label>

          <label className="safety">
            <input type="checkbox" checked={safetyAck} onChange={(e) => setSafetyAck(e.target.checked)} />
            I understand config updates affect rebalance behavior.
          </label>

          <div className="abiInfo">
            <p>Shared ABIs loaded: hook {abiStats.hookItems}, executor {abiStats.executorItems}, strategy {abiStats.strategyItems}</p>
            <p>Callback Proxy: {callbackProxy ?? 'Not configured for this chain'}</p>
          </div>
        </article>
      </section>

      <section className="layout">
        <article className="card">
          <h2>Lifecycle Timeline</h2>
          <ol className="timeline">
            {events.map((event) => (
              <li key={event.id}>
                <div className="eventHead">
                  <span className={`stage ${event.stage}`}>{event.stage}</span>
                  <span>{new Date(event.timestamp).toLocaleTimeString()}</span>
                </div>
                <p>{event.summary}</p>
              </li>
            ))}
          </ol>
        </article>

        <article className="card">
          <h2>Event Viewer</h2>
          <div className="viewer">
            {events.map((event) => (
              <pre key={`raw-${event.id}`}>{JSON.stringify(event, null, 2)}</pre>
            ))}
          </div>
        </article>
      </section>
    </div>
  );
}
