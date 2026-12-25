export interface TextLinkToken {
  type: 'text' | 'link';
  value: string;
  href?: string;
}

const URL_SPLIT_RE = /(https?:\/\/[^\s]+)/gi;
const ALWAYS_STRIP_TRAILING = new Set(['.', ',', ';', ':', '!', '?', '"', "'", '>', '}']);

function splitTrailingPunctuation(rawUrl: string): { candidate: string; trailing: string } {
  let openParens = 0;
  let closeParens = 0;
  let openBrackets = 0;
  let closeBrackets = 0;

  for (let i = 0; i < rawUrl.length; i += 1) {
    const ch = rawUrl[i];
    if (ch === '(') openParens += 1;
    else if (ch === ')') closeParens += 1;
    else if (ch === '[') openBrackets += 1;
    else if (ch === ']') closeBrackets += 1;
  }

  let end = rawUrl.length;
  while (end > 0) {
    const ch = rawUrl[end - 1];
    if (ALWAYS_STRIP_TRAILING.has(ch)) {
      end -= 1;
      continue;
    }
    if (ch === ')' && closeParens > openParens) {
      closeParens -= 1;
      end -= 1;
      continue;
    }
    if (ch === ']' && closeBrackets > openBrackets) {
      closeBrackets -= 1;
      end -= 1;
      continue;
    }
    break;
  }

  return {
    candidate: rawUrl.slice(0, end),
    trailing: rawUrl.slice(end),
  };
}

export function tokenizeTextWithSafeLinks(text: string): TextLinkToken[] {
  if (!text) return [];
  const parts = text.split(URL_SPLIT_RE);
  const tokens: TextLinkToken[] = [];
  let pendingPrefix = '';

  for (const rawPart of parts) {
    if (!rawPart) continue;

    if (/^https?:\/\//i.test(rawPart)) {
      const { candidate, trailing } = splitTrailingPunctuation(rawPart);

      let safeHref: string | null = null;
      if (candidate) {
        try {
          const parsed = new URL(candidate);
          if (
            (parsed.protocol === 'http:' || parsed.protocol === 'https:') &&
            parsed.hostname.length > 0 &&
            !parsed.username &&
            !parsed.password
          ) {
            safeHref = parsed.href;
          }
        } catch {
          safeHref = null;
        }
      }

      if (pendingPrefix) {
        tokens.push({ type: 'text', value: pendingPrefix });
        pendingPrefix = '';
      }

      if (safeHref) {
        tokens.push({ type: 'link', value: candidate, href: safeHref });
        if (trailing) {
          pendingPrefix = trailing;
        }
      } else {
        tokens.push({ type: 'text', value: rawPart });
      }
    } else {
      tokens.push({ type: 'text', value: pendingPrefix + rawPart });
      pendingPrefix = '';
    }
  }

  if (pendingPrefix) {
    tokens.push({ type: 'text', value: pendingPrefix });
  }

  return tokens;
}
