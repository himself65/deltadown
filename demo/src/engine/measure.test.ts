import { Lexer, marked } from 'marked';
import { afterEach, expect, it, vi } from 'vitest';
import { measure } from './measure.ts';

afterEach(() => {
  vi.restoreAllMocks();
});

it.each(['tokens', 'html'] as const)('verifies and times every prefix in %s mode', (mode) => {
  const chunks = ['A | B\r', '\n--- | ---\n', 'x | [go][id]\n', 'y | **ok**\n', '\n[id]: /', 'go'];
  const progress: number[] = [];
  const result = measure({ chunks, mode }, (completed, total) => {
    progress.push(completed / total);
  });
  expect(result.mismatch).toBeNull();
  expect(result.stats.writes).toBe(chunks.length);
  expect(result.stats.tables).toBeGreaterThan(0);
  expect(result.stats.fallback).toBeGreaterThan(0);
  expect(result.units).toHaveLength(chunks.length);
  expect(result.units.reduce((sum, value) => sum + value, 0)).toBe(
    result.stats.lexUnits + result.stats.inlineUnits + result.stats.tableUnits,
  );
  expect(progress[0]).toBe(0);
  expect(progress.at(-1)).toBe(1);
  for (const series of [result.stock, result.incremental]) {
    expect(series).toHaveLength(chunks.length);
    for (const [index, ms] of series.entries()) {
      expect(Number.isFinite(ms)).toBe(true);
      expect(ms).toBeGreaterThanOrEqual(series[index - 1] ?? 0);
    }
  }
});

it('counts direct inline suffixes and literal fast paths separately for each write', () => {
  const lead = 'Here **we** go';
  const { units } = measure({ mode: 'tokens', chunks: [lead, '!', ' *Now*', ' _yes_'] });
  expect(units).toEqual([0, 0, 0, ' go! *Now* _yes_'.length]);
  expect(measure({ mode: 'tokens', chunks: ['Hello', ' world', '.'] }).units).toEqual([0, 0, 0]);
});

it.each(['tokens', 'html'] as const)('reports the first link-only mismatch in %s mode', (mode) => {
  vi.spyOn(marked, 'lexer').mockImplementation((source) => {
    const tokens = Lexer.lex(source);
    if (source === 'ab' || source === 'abc') tokens.links.extra = { href: '/', title: 'extra' };
    return tokens;
  });
  const result = measure({ mode, chunks: ['a', 'b', 'c', 'd'] });
  expect(result.mismatch).toBe(2);
});

it('plots each median-total replay, keeping its original cumulative trace', () => {
  // Calibration for both parsers, then five pairs in alternating order.
  // An outlier in the middle of a trace must survive if its total is the median.
  const runs: [number, number][] = [
    [1, 5],
    [1, 5],
    [1, 10],
    [1, 7],
    [2, 6],
    [2, 11],
    [9, 12],
    [1, 9],
    [6, 8],
    [3, 13],
    [2, 14],
    [2, 10],
  ];
  const ticks = runs.flatMap(([first, last], index) => {
    const start = index * 20;
    return [start, start + first, start + last];
  });
  vi.spyOn(performance, 'now').mockImplementation(() => {
    const tick = ticks.shift();
    if (tick === undefined) throw new Error('Unexpected clock read');
    return tick;
  });
  const result = measure({ mode: 'tokens', chunks: ['a', 'b'] });
  expect(result.stock).toEqual([9, 12]);
  expect(result.incremental).toEqual([6, 8]);
});

it('preserves actual zero timings when clock resolution is insufficient', () => {
  vi.spyOn(performance, 'now').mockReturnValue(0);
  const result = measure({ mode: 'tokens', chunks: ['a', 'b'] });
  expect(result.stock).toEqual([0, 0]);
  expect(result.incremental).toEqual([0, 0]);
  expect(result.samples).toEqual({ stock: 32, incremental: 32 });
});

it('rejects a benchmark without prefixes', () => {
  expect(() => measure({ mode: 'html', chunks: [] })).toThrow('at least one chunk');
});
