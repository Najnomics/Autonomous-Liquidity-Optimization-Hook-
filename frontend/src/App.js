import { jsx as _jsx, jsxs as _jsxs } from "react/jsx-runtime";
import { useMemo, useState } from 'react';
import hookAbi from '@shared/abis/LiquidityOptimizationHook.json';
import executorAbi from '@shared/abis/RebalanceExecutor.json';
import strategyAbi from '@shared/abis/StrategyManager.json';
import { CALLBACK_PROXY_BY_CHAIN, CHAIN_LABELS, DEFAULT_CONFIG } from '@shared/constants/protocol';
const now = () => Date.now();
export function App() {
    const [wallet, setWallet] = useState('');
    const [chainId, setChainId] = useState(11155111);
    const [tick, setTick] = useState(-420);
    const [volatility, setVolatility] = useState(18);
    const [regime, setRegime] = useState('MID');
    const [nonce, setNonce] = useState(0);
    const [safetyAck, setSafetyAck] = useState(false);
    const [config, setConfig] = useState(DEFAULT_CONFIG);
    const [events, setEvents] = useState([]);
    const [ranges, setRanges] = useState([
        { lowerTick: -720, upperTick: -120, centerTick: -420, timestamp: now() }
    ]);
    const activeRange = ranges[ranges.length - 1];
    const abiStats = useMemo(() => ({
        hookItems: hookAbi.length,
        executorItems: executorAbi.length,
        strategyItems: strategyAbi.length
    }), []);
    const callbackProxy = CALLBACK_PROXY_BY_CHAIN[chainId];
    async function connectWallet() {
        if (!window.ethereum)
            return;
        const accounts = (await window.ethereum.request({ method: 'eth_requestAccounts' }));
        setWallet(accounts[0] ?? '');
    }
    async function switchToSepolia() {
        if (!window.ethereum)
            return;
        await window.ethereum.request({
            method: 'wallet_switchEthereumChain',
            params: [{ chainId: '0xaa36a7' }]
        });
        setChainId(11155111);
    }
    function pushEvent(event) {
        setEvents((prev) => [event, ...prev].slice(0, 24));
    }
    function classifyRegime(metric) {
        if (metric <= config.lowVolThreshold)
            return 'LOW';
        if (metric >= config.highVolThreshold)
            return 'HIGH';
        return 'MID';
    }
    function pickWidth(nextRegime) {
        if (nextRegime === 'LOW')
            return config.lowWidth;
        if (nextRegime === 'HIGH')
            return config.highWidth;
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
        if (!safetyAck)
            return;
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
    return (_jsxs("div", { className: "page", children: [_jsxs("header", { className: "hero", children: [_jsxs("div", { children: [_jsx("p", { className: "eyebrow", children: "Autonomous Liquidity Optimization Hook" }), _jsx("h1", { children: "Institutional LP Control Room" }), _jsx("p", { className: "subcopy", children: "Deterministic volatility-adaptive ranges with Reactive callback execution and Uniswap v4 hook telemetry." })] }), _jsxs("div", { className: "walletBox", children: [_jsx("p", { children: wallet ? `Wallet: ${wallet.slice(0, 6)}...${wallet.slice(-4)}` : 'Wallet not connected' }), _jsxs("p", { children: ["Network: ", CHAIN_LABELS[chainId] ?? `Chain ${chainId}`] }), _jsxs("div", { className: "walletButtons", children: [_jsx("button", { onClick: connectWallet, children: "Connect Wallet" }), _jsx("button", { onClick: switchToSepolia, children: "Switch Sepolia" })] })] })] }), _jsxs("section", { className: "metrics", children: [_jsxs("article", { children: [_jsx("h3", { children: "Current Tick" }), _jsx("p", { children: tick })] }), _jsxs("article", { children: [_jsx("h3", { children: "Volatility Proxy" }), _jsx("p", { children: volatility })] }), _jsxs("article", { children: [_jsx("h3", { children: "Regime" }), _jsx("p", { children: regime })] }), _jsxs("article", { children: [_jsx("h3", { children: "Nonce" }), _jsx("p", { children: nonce })] })] }), _jsxs("section", { className: "layout", children: [_jsxs("article", { className: "card rangeCard", children: [_jsx("h2", { children: "Range Visualizer" }), _jsxs("svg", { viewBox: "0 0 1000 180", className: "rangeViz", role: "img", "aria-label": "Active LP range", children: [_jsx("line", { x1: "0", y1: "90", x2: "1000", y2: "90", className: "axis" }), _jsx("rect", { x: Math.max(0, 500 + activeRange.lowerTick / 4), y: 50, width: Math.max(12, (activeRange.upperTick - activeRange.lowerTick) / 4), height: 80, className: "rangeBand" }), _jsx("line", { x1: "500", y1: "30", x2: "500", y2: "150", className: "currentTick" })] }), _jsxs("p", { children: ["Active range: ", _jsx("strong", { children: activeRange.lowerTick }), " to ", _jsx("strong", { children: activeRange.upperTick })] }), _jsxs("div", { className: "actions", children: [_jsx("button", { onClick: simulateSwap, children: "1. Simulate Swap" }), _jsx("button", { onClick: simulateDecision, children: "2. Evaluate Strategy" }), _jsx("button", { onClick: simulateCallbackAndRebalance, children: "3. Execute Callback Rebalance" })] })] }), _jsxs("article", { className: "card", children: [_jsx("h2", { children: "Strategy Controls" }), _jsxs("label", { children: ["Low Vol Threshold", _jsx("input", { type: "number", value: config.lowVolThreshold, onChange: (e) => setConfig({ ...config, lowVolThreshold: Number(e.target.value) }) })] }), _jsxs("label", { children: ["High Vol Threshold", _jsx("input", { type: "number", value: config.highVolThreshold, onChange: (e) => setConfig({ ...config, highVolThreshold: Number(e.target.value) }) })] }), _jsxs("label", { children: ["Cooldown Seconds", _jsx("input", { type: "number", value: config.cooldownSeconds, onChange: (e) => setConfig({ ...config, cooldownSeconds: Number(e.target.value) }) })] }), _jsxs("label", { children: ["Minimum Tick Move", _jsx("input", { type: "number", value: config.minTickMove, onChange: (e) => setConfig({ ...config, minTickMove: Number(e.target.value) }) })] }), _jsxs("label", { className: "safety", children: [_jsx("input", { type: "checkbox", checked: safetyAck, onChange: (e) => setSafetyAck(e.target.checked) }), "I understand config updates affect rebalance behavior."] }), _jsxs("div", { className: "abiInfo", children: [_jsxs("p", { children: ["Shared ABIs loaded: hook ", abiStats.hookItems, ", executor ", abiStats.executorItems, ", strategy ", abiStats.strategyItems] }), _jsxs("p", { children: ["Callback Proxy: ", callbackProxy ?? 'Not configured for this chain'] })] })] })] }), _jsxs("section", { className: "layout", children: [_jsxs("article", { className: "card", children: [_jsx("h2", { children: "Lifecycle Timeline" }), _jsx("ol", { className: "timeline", children: events.map((event) => (_jsxs("li", { children: [_jsxs("div", { className: "eventHead", children: [_jsx("span", { className: `stage ${event.stage}`, children: event.stage }), _jsx("span", { children: new Date(event.timestamp).toLocaleTimeString() })] }), _jsx("p", { children: event.summary })] }, event.id))) })] }), _jsxs("article", { className: "card", children: [_jsx("h2", { children: "Event Viewer" }), _jsx("div", { className: "viewer", children: events.map((event) => (_jsx("pre", { children: JSON.stringify(event, null, 2) }, `raw-${event.id}`))) })] })] })] }));
}
