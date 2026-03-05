export type Regime = 'LOW' | 'MID' | 'HIGH';

export type RangePoint = {
  lowerTick: number;
  upperTick: number;
  centerTick: number;
  timestamp: number;
};

export type StrategyEvent = {
  id: string;
  stage: 'swap' | 'telemetry' | 'decision' | 'callback' | 'rebalance';
  summary: string;
  timestamp: number;
  payload: Record<string, string | number>;
};
