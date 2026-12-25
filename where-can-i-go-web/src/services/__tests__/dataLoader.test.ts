import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  __clearDataLoaderCacheForTests,
  loadCountries,
  loadDefaultVisas,
} from '../dataLoader';

describe('dataLoader', () => {
  beforeEach(() => {
    __clearDataLoaderCacheForTests();
  });

  afterEach(() => {
    vi.restoreAllMocks();
    vi.useRealTimers();
  });

  it('evicts rejected promises from cache so subsequent retries succeed', async () => {
    const fetchMock = vi
      .spyOn(globalThis, 'fetch')
      .mockRejectedValueOnce(new Error('network down'))
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify([{ code: 'JPN', iso2: 'JP', name: 'Japan', flag: '🇯🇵' }]),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        ),
      );

    await expect(loadCountries()).rejects.toThrow('network down');
    const countries = await loadCountries();
    expect(countries).toHaveLength(1);
    expect(countries[0].code).toBe('JPN');
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('surfaces errors in loadDefaultVisas instead of silently returning empty entries', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(
      new Response('Not found', { status: 404 }),
    );

    await expect(loadDefaultVisas('HKG')).rejects.toThrow(/404/);
  });

  it('aborts stalled fetch requests when timeout elapses', async () => {
    vi.useFakeTimers();
    vi.spyOn(globalThis, 'fetch').mockImplementationOnce((_input, init) => {
      return new Promise((_resolve, reject) => {
        init?.signal?.addEventListener('abort', () => {
          reject(new DOMException('The operation was aborted.', 'AbortError'));
        });
      });
    });

    const promise = loadCountries();
    const expectation = expect(promise).rejects.toThrow(/aborted|timed out/i);
    await vi.advanceTimersByTimeAsync(15_500);
    await expectation;
  });
});
