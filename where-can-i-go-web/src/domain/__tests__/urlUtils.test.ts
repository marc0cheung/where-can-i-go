import { describe, expect, it } from 'vitest';
import { tokenizeTextWithSafeLinks } from '../urlUtils';

describe('tokenizeTextWithSafeLinks', () => {
  it('returns plain text when no URLs exist', () => {
    expect(tokenizeTextWithSafeLinks('Visa free up to 90 days.')).toEqual([
      { type: 'text', value: 'Visa free up to 90 days.' },
    ]);
  });

  it('strips trailing punctuation from URLs and preserves punctuation as text', () => {
    expect(
      tokenizeTextWithSafeLinks('Apply at https://visa.visitsaudi.com. Thanks!'),
    ).toEqual([
      { type: 'text', value: 'Apply at ' },
      {
        type: 'link',
        value: 'https://visa.visitsaudi.com',
        href: 'https://visa.visitsaudi.com/',
      },
      { type: 'text', value: '. Thanks!' },
    ]);

    expect(
      tokenizeTextWithSafeLinks('(see https://e-visa.gov.uz).'),
    ).toEqual([
      { type: 'text', value: '(see ' },
      {
        type: 'link',
        value: 'https://e-visa.gov.uz',
        href: 'https://e-visa.gov.uz/',
      },
      { type: 'text', value: ').' },
    ]);
  });

  it('rejects non-http/https schemes and malformed URLs as plain text', () => {
    expect(
      tokenizeTextWithSafeLinks('javascript:alert(1) data:text/html,hi'),
    ).toEqual([
      { type: 'text', value: 'javascript:alert(1) data:text/html,hi' },
    ]);

    expect(
      tokenizeTextWithSafeLinks('Broken https://[invalid-host]/path here'),
    ).toEqual([
      { type: 'text', value: 'Broken ' },
      { type: 'text', value: 'https://[invalid-host]/path' },
      { type: 'text', value: ' here' },
    ]);
  });

  it('handles multiple URLs and query parameters cleanly', () => {
    const tokens = tokenizeTextWithSafeLinks(
      'One: https://example.com/a?x=1&y=2, Two: http://sub.example.org/path;',
    );
    expect(tokens.filter((t) => t.type === 'link')).toEqual([
      {
        type: 'link',
        value: 'https://example.com/a?x=1&y=2',
        href: 'https://example.com/a?x=1&y=2',
      },
      {
        type: 'link',
        value: 'http://sub.example.org/path',
        href: 'http://sub.example.org/path',
      },
    ]);
  });

  it('handles uppercase schemes, balanced parentheses, and trailing quotes/exclamation marks', () => {
    expect(
      tokenizeTextWithSafeLinks('Check HTTPS://en.wikipedia.org/wiki/Visa_(document)!'),
    ).toEqual([
      { type: 'text', value: 'Check ' },
      {
        type: 'link',
        value: 'HTTPS://en.wikipedia.org/wiki/Visa_(document)',
        href: 'https://en.wikipedia.org/wiki/Visa_(document)',
      },
      { type: 'text', value: '!' },
    ]);

    expect(
      tokenizeTextWithSafeLinks('(see https://en.wikipedia.org/wiki/Visa_(document)). "https://example.com/test"?'),
    ).toEqual([
      { type: 'text', value: '(see ' },
      {
        type: 'link',
        value: 'https://en.wikipedia.org/wiki/Visa_(document)',
        href: 'https://en.wikipedia.org/wiki/Visa_(document)',
      },
      { type: 'text', value: '). "' },
      {
        type: 'link',
        value: 'https://example.com/test',
        href: 'https://example.com/test',
      },
      { type: 'text', value: '"?' },
    ]);
  });

  it('rejects URLs containing userinfo to prevent spoofing', () => {
    expect(
      tokenizeTextWithSafeLinks('Visit https://trusted.gov@evil.test and https://u:p@evil.test'),
    ).toEqual([
      { type: 'text', value: 'Visit ' },
      { type: 'text', value: 'https://trusted.gov@evil.test' },
      { type: 'text', value: ' and ' },
      { type: 'text', value: 'https://u:p@evil.test' },
    ]);
  });

  it('does not suffer O(N^2) ReDoS on 50,000 repeated punctuation characters', () => {
    const payload = `https://example.com/${'.'.repeat(50_000)}a`;
    const start = performance.now();
    const tokens = tokenizeTextWithSafeLinks(payload);
    const elapsedMs = performance.now() - start;
    expect(elapsedMs).toBeLessThan(50);
    expect(tokens).toHaveLength(1);
    expect(tokens[0].type).toBe('link');
  });
});
