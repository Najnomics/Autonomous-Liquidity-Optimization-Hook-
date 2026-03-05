export const CHAIN_LABELS: Record<number, string> = {
  31337: 'Anvil Local',
  11155111: 'Ethereum Sepolia',
  5318007: 'Reactive Lasna'
};

export const CALLBACK_PROXY_BY_CHAIN: Record<number, `0x${string}`> = {
  11155111: '0xc9f36411C9897e7F959D99ffca2a0Ba7ee0D7bDA',
  5318007: '0x0000000000000000000000000000000000fffFfF'
};

export const DEFAULT_CONFIG = {
  lowVolThreshold: 10,
  highVolThreshold: 40,
  lowWidth: 180,
  midWidth: 300,
  highWidth: 900,
  cooldownSeconds: 300,
  minTickMove: 60
};

export const TELEMETRY_EVENT_SIG = 'TelemetryEmitted(bytes32,int24,int24,uint128,uint24,uint256,uint256,uint256,uint256)';
