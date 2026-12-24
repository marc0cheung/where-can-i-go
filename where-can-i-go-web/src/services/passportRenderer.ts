import type { TravelStats } from '../domain/travelStats';
import { TRAVEL_CARD_GRADIENT, type ResolvedLanguage } from '../domain/types';
import type { WorldFlatShapes } from './dataLoader';
import { formatYmd } from '../i18n/useI18n';
import { TRANSLATIONS } from '../i18n/translations';

export type PassportLayout = 'card' | 'story';
export type PassportBackdrop = 'night' | 'sunset' | 'sand' | 'black' | 'white';

export interface PassportRenderOptions {
  layout: PassportLayout;
  backdrop: PassportBackdrop;
  showsDates: boolean;
  showsDays: boolean;
  showsHandle: boolean;
  lang: ResolvedLanguage;
}

const FONT_STACK =
  '-apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, "PingFang TC", "PingFang SC", "Noto Sans TC", "Noto Sans SC", sans-serif';

function drawRoundedRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function fillBackdrop(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  backdrop: PassportBackdrop,
) {
  const grad = ctx.createLinearGradient(0, 0, 0, h);
  switch (backdrop) {
    case 'night':
      grad.addColorStop(0, '#331C61');
      grad.addColorStop(1, '#081A33');
      break;
    case 'sunset':
      grad.addColorStop(0, '#FC9E54');
      grad.addColorStop(1, '#D64587');
      break;
    case 'sand':
      grad.addColorStop(0, '#F7F0E0');
      grad.addColorStop(1, '#DED1BA');
      break;
    case 'black':
      grad.addColorStop(0, '#000000');
      grad.addColorStop(1, '#000000');
      break;
    case 'white':
      grad.addColorStop(0, '#FFFFFF');
      grad.addColorStop(1, '#FFFFFF');
      break;
  }
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, w, h);
}

function drawWorldMap(
  ctx: CanvasRenderingContext2D,
  shapes: WorldFlatShapes,
  visitedSet: Set<string>,
  x: number,
  y: number,
  width: number,
  height: number,
) {
  // Draw unvisited countries first, then visited countries on top.
  const entries = Object.entries(shapes);
  const drawGroup = (wantVisited: boolean, fill: string) => {
    ctx.fillStyle = fill;
    ctx.beginPath();
    for (const [iso3, polys] of entries) {
      const isVisited = visitedSet.has(iso3);
      if (isVisited !== wantVisited) continue;
      for (const rings of polys) {
        for (const ring of rings) {
          if (ring.length < 3) continue;
          ctx.moveTo(x + ring[0][0] * width, y + ring[0][1] * height);
          for (let i = 1; i < ring.length; i++) {
            ctx.lineTo(x + ring[i][0] * width, y + ring[i][1] * height);
          }
          ctx.closePath();
        }
      }
    }
    ctx.fill('evenodd');
  };

  drawGroup(false, 'rgba(255, 255, 255, 0.22)');
  drawGroup(true, '#F59E0B');
}

function measureCardHeight(
  stats: TravelStats,
  options: PassportRenderOptions,
  cardW: number,
  scale: number,
): number {
  const pad = 44 * scale;
  const mapH = (cardW - pad * 2) * (139 / 360);
  const flags = stats.flags.slice(0, 30);
  const flagCols = Math.max(1, Math.floor((cardW - pad * 2) / (52 * scale)));
  const flagRows = flags.length > 0 ? Math.ceil(flags.length / flagCols) : 0;

  let h = pad;
  h += mapH + 34 * scale; // map + gap
  h += 28 * scale; // title
  h += 116 * scale; // big numbers + labels
  if (flagRows > 0) {
    h += flagRows * 46 * scale + 26 * scale;
  }
  h += 86 * scale; // continents / days
  if (options.showsDates && stats.firstTrip) {
    h += 76 * scale;
  }
  h += options.showsHandle ? 62 * scale : 36 * scale; // footer
  h += pad;
  return Math.round(h);
}

export function renderTravelPassportCanvas(
  canvas: HTMLCanvasElement,
  stats: TravelStats,
  shapes: WorldFlatShapes,
  options: PassportRenderOptions,
) {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const t = TRANSLATIONS[options.lang];
  const visitedSet = new Set(stats.visitedCodes.map((c) => c.toUpperCase()));

  const isStory = options.layout === 'story';
  const cardScale = 1;
  const cardW = isStory ? 900 : 960;
  const cardH = measureCardHeight(stats, options, cardW, cardScale);

  const outW = isStory ? 1080 : cardW;
  const outH = isStory ? 1920 : cardH;
  canvas.width = outW;
  canvas.height = outH;

  ctx.clearRect(0, 0, outW, outH);

  let cardX = 0;
  let cardY = 0;
  if (isStory) {
    fillBackdrop(ctx, outW, outH, options.backdrop);
    cardX = Math.round((outW - cardW) / 2);
    cardY = Math.round((outH - cardH) / 2);

    // Subtle elevation shadow behind the card on story canvas
    ctx.save();
    ctx.shadowColor = 'rgba(0, 0, 0, 0.35)';
    ctx.shadowBlur = 60;
    ctx.shadowOffsetY = 24;
    drawRoundedRect(ctx, cardX, cardY, cardW, cardH, 54);
    ctx.fillStyle = TRAVEL_CARD_GRADIENT[0];
    ctx.fill();
    ctx.restore();
  }

  // Card clip & gradient background
  ctx.save();
  drawRoundedRect(ctx, cardX, cardY, cardW, cardH, isStory ? 54 : 48);
  ctx.clip();

  const cardGrad = ctx.createLinearGradient(cardX, cardY, cardX + cardW, cardY + cardH);
  cardGrad.addColorStop(0, TRAVEL_CARD_GRADIENT[0]);
  cardGrad.addColorStop(1, TRAVEL_CARD_GRADIENT[1]);
  ctx.fillStyle = cardGrad;
  ctx.fillRect(cardX, cardY, cardW, cardH);

  // Subtle ambient glow top-right
  const glow = ctx.createRadialGradient(
    cardX + cardW * 0.82,
    cardY + cardH * 0.12,
    10,
    cardX + cardW * 0.82,
    cardY + cardH * 0.12,
    cardW * 0.55,
  );
  glow.addColorStop(0, 'rgba(255, 255, 255, 0.10)');
  glow.addColorStop(1, 'rgba(255, 255, 255, 0)');
  ctx.fillStyle = glow;
  ctx.fillRect(cardX, cardY, cardW, cardH);

  const pad = 44;
  const contentX = cardX + pad;
  const contentW = cardW - pad * 2;
  let y = cardY + pad;

  // Flat world map
  const mapH = contentW * (139 / 360);
  drawWorldMap(ctx, shapes, visitedSet, contentX, y, contentW, mapH);
  y += mapH + 34;

  // Section header
  ctx.textBaseline = 'top';
  ctx.fillStyle = 'rgba(255, 255, 255, 0.72)';
  ctx.font = `700 22px ${FONT_STACK}`;
  ctx.fillText(t.whereIveBeen.toUpperCase(), contentX, y);
  y += 32;

  // Big primary counters: countries & trips
  const colW = contentW / 2;
  const drawBigCounter = (cx: number, value: number, label: string) => {
    ctx.fillStyle = '#FFFFFF';
    ctx.font = `800 72px ${FONT_STACK}`;
    ctx.fillText(value.toLocaleString(options.lang), cx, y);
    ctx.fillStyle = 'rgba(255, 255, 255, 0.86)';
    ctx.font = `600 32px ${FONT_STACK}`;
    ctx.fillText(label, cx, y + 76);
  };

  drawBigCounter(
    contentX,
    stats.countryCount,
    stats.countryCount === 1 ? t.countryLabel : t.countriesLabel,
  );
  drawBigCounter(
    contentX + colW,
    stats.tripCount,
    stats.tripCount === 1 ? t.tripLabel : t.tripsLabel,
  );
  y += 126;

  // Flag strip (up to 30 flags)
  const flags = stats.flags.slice(0, 30);
  if (flags.length > 0) {
    const cellW = 52;
    const cols = Math.max(1, Math.floor(contentW / cellW));
    ctx.font = `36px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif`;
    flags.forEach((flag, idx) => {
      const col = idx % cols;
      const row = Math.floor(idx / cols);
      ctx.fillText(flag, contentX + col * cellW, y + row * 46);
    });
    const rows = Math.ceil(flags.length / cols);
    y += rows * 46 + 22;
  }

  // Secondary counters: continents & optional days
  const drawStat = (cx: number, value: string, label: string) => {
    ctx.fillStyle = '#FFFFFF';
    ctx.font = `700 44px ${FONT_STACK}`;
    ctx.fillText(value, cx, y);
    ctx.fillStyle = 'rgba(255, 255, 255, 0.72)';
    ctx.font = `600 20px ${FONT_STACK}`;
    ctx.fillText(label.toUpperCase(), cx, y + 50);
  };

  drawStat(
    contentX,
    String(stats.continentCount),
    stats.continentCount === 1 ? t.continentLabel : t.continentsLabel,
  );
  if (options.showsDays) {
    drawStat(contentX + colW, String(stats.totalDays), t.daysLabel);
  }
  y += 88;

  // Optional first/latest dates
  if (options.showsDates && stats.firstTrip) {
    const drawDateBlock = (cx: number, label: string, ymd: string) => {
      ctx.fillStyle = 'rgba(255, 255, 255, 0.7)';
      ctx.font = `600 18px ${FONT_STACK}`;
      ctx.fillText(label.toUpperCase(), cx, y);
      ctx.fillStyle = '#FFFFFF';
      ctx.font = `600 28px ${FONT_STACK}`;
      ctx.fillText(formatYmd(ymd, options.lang), cx, y + 26);
    };

    drawDateBlock(contentX, t.firstTrip, stats.firstTrip);
    if (stats.lastTrip) {
      drawDateBlock(contentX + colW, t.latestTrip, stats.lastTrip);
    }
    y += 74;
  }

  // Footer
  ctx.fillStyle = 'rgba(255, 255, 255, 0.56)';
  ctx.font = `500 21px ${FONT_STACK}`;
  ctx.fillText(t.trackedWith, contentX, y);
  if (options.showsHandle) {
    ctx.fillStyle = 'rgba(255, 255, 255, 0.78)';
    ctx.font = `600 21px ${FONT_STACK}`;
    ctx.fillText('@wherecanigo_app', contentX, y + 28);
  }

  ctx.restore();
}

export function canvasToPngBlob(canvas: HTMLCanvasElement): Promise<Blob | null> {
  return new Promise((resolve) => {
    canvas.toBlob((blob) => resolve(blob), 'image/png', 1);
  });
}
